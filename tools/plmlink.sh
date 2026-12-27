#!/bin/sh
# Compile C or translated modules with SDCC and link them to a program for CP/M or MP/M, or to
# the resident (.rsp) or banked (.brs) part of a system process of MP/M II.
#
# usage: plmlink.sh [-l] [-m BYTES] [-s STACK] [-M MAP] -o PROGRAM.prl|.com|.rsp|.brs FILE.c|FILE.rel...
#   -l  a loader like MPMLDR: a .com file that runs without a system, below its BDOS at 0D00H
#   -m  memory the program wants behind itself (for MEMORY), only for a .prl file
#   -s  bytes of stack, normally 256, with -l 64; 0 for a .brs file leaves the stack of its source
#   -M  keep the map of the first link in this file
#
# For a .rsp or .brs file, translate with --strict-layout and give the .c files: the system
# knows the DATA at the start by its place, so the code gets an area of its own behind it.
#
# SDCC selects the compiler. SDCC_FLAGS replaces the options for speed against size; PLMIMAGE is the image tool
# if it is neither next to this script nor in build/release.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
usage() {
    sed -n 's/^# \{0,1\}//; 5,10p' "$0" >&2
    exit 2
}

memory=0
stack=
loader=
output=
map=
while getopts lm:s:o:M: option; do
    case $option in
    l) loader=yes ;;
    m) memory=$OPTARG ;;
    s) stack=$OPTARG ;;
    o) output=$OPTARG ;;
    M) map=$OPTARG ;;
    *) usage ;;
    esac
done
shift $((OPTIND - 1))
[ $# -gt 0 ] || usage
case $output in
*.[pP][rR][lL]) kind=prl ;;
*.[cC][oO][mM]) kind=com ;;
*.[rR][sS][pP]) kind=rsp ;;
*.[bB][rR][sS]) kind=brs ;;
*) usage ;;
esac

if [ -d "$here/../adapters" ]; then # the source tree
    adapters=$here/../adapters
    runtime=$here/../../plm80c/runtime
    image=$here/../build/release/plmimage
else # installed
    adapters=$here/../share/sdcc-cpm
    runtime=$here/../share/plm80c
    image=$here/plmimage
fi
runtime=${PLM_RUNTIME:-$runtime}
include=
if [ -f "$runtime/plm80.h" ]; then
    include=$runtime
fi
image=${PLMIMAGE:-$image}
flags=${SDCC_FLAGS---max-allocs-per-node 200}
first=0x0100 # the address of the first link; the second is 0100H higher
second=0x0200
start=mpm/start.s
case $kind in
rsp | brs)
    first=0x0000
    second=0x0100
    start=mpm-resident/$kind.s
    flags="$flags --codeseg PLM_CODE --constseg CODE"
    ;;
esac

if [ -n "$loader" ]; then
    [ "$kind" = com ] || usage
    start=mpm-loader/start.s
    stack=${stack:-64}
fi
stack=${stack:-256}
for value in "$memory" "$stack"; do
    case $value in
    '' | *[!0-9]*)
        echo "plmlink: '$value' is not a number of bytes" >&2
        exit 2
        ;;
    esac
done
[ "$memory" -eq 0 ] || [ "$kind" = prl ] || {
    echo 'plmlink: -m is only for a .prl file; a .com file always gets all memory' >&2
    exit 2
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

count=0
native=
translated=
objects=
last= # the module with a variable that must be the last thing in memory
for file; do
    case $file in
    *.rel) object=$file ;;
    *.c)
        count=$((count + 1))
        object=$tmp/$count.rel
        # shellcheck disable=SC2086 # flags are separate words
        "${SDCC:-sdcc}" -mz80 --std-c11 $flags ${include:+-I "$include"} -c -o "$object" "$file"
        ;;
    *) usage ;;
    esac
    sed -n 's/^S _\(plm_[a-z0-9_]*\) Ref.*/\1/p' "$object" >>"$tmp/needed"
    if grep -q '^S _main Def' "$object"; then native=yes; fi
    if grep -q '^S _plm_main Def' "$object"; then translated=yes; fi
    if grep '^S _plm_last Def' "$object" >/dev/null; then
        [ -z "$last" ] || {
            echo "plmlink: two modules want to be the last in memory: $last and $file" >&2
            exit 1
        }
        last=$object
    else
        objects="$objects
$object"
    fi
done

needed=$(sort -u "$tmp/needed" | sed 's/^/-DNEED_/')
# The adapter comes first: it sets the order of the areas.
{
    echo "STACK_SIZE = $stack"
    if [ "$start" = mpm/start.s ] && [ -n "$native" ] && [ -z "$translated" ]; then
        echo 'C_MAIN = 1'
        echo 'NEED_plm_leave = 1'
    elif grep -qx plm_leave "$tmp/needed"; then
        echo 'NEED_plm_leave = 1'
    fi
    cat "$adapters/$start"
} >"$tmp/start.s"
sdasz80 -o "$tmp/start.rel" "$tmp/start.s"
# Handwritten C can link without the translator or its runtime.
if [ -n "$needed" ] && [ -f "$runtime/plm80.c" ]; then
    # shellcheck disable=SC2086 # flags are separate words
    "${SDCC:-sdcc}" -mz80 --std-c11 $flags -DPLM_SELECT $needed -I "$runtime" -c \
        -o "$tmp/plm80.rel" "$runtime/plm80.c"
    objects="$objects
$tmp/plm80.rel"
fi

link() { # ADDRESS: everything in one piece from there
    IFS='
'
    # shellcheck disable=SC2086 # one word for each line
    "${SDCC:-sdcc}" -mz80 --no-std-crt0 --code-loc "$1" --data-loc 0 -o "$tmp/$1.ihx" \
        "$tmp/start.rel" $objects $last
    unset IFS
}
link "$first"
[ -z "$map" ] || cp "$tmp/$first.map" "$map"
address() { sed -n "s/^DEF $1 //p" "$tmp/$first.noi"; }
[ $(($(address _plm_memory))) -le $((0xFFFF - second)) ] || {
    echo 'plmlink: the program and its variables do not fit into 64 KiB' >&2
    exit 1
}
[ -z "$loader" ] || [ $(($(address _plm_memory))) -le $((0xD00)) ] || {
    echo "plmlink: the loader ends at $(address _plm_memory), behind the start of its BDOS at 0x0D00" >&2
    exit 1
}
options="-b $first -m $memory -e $(address _plm_memory)"
values=$(address l__INITIALIZER)
[ $((values)) -eq 0 ] ||
    options="$options -i $(address s__INITIALIZER),$(address s__INITIALIZED),$values"
if [ "$kind" = brs ] && [ $((stack)) -ne 0 ]; then
    options="$options -s $(address _plm_stack)"
fi
if [ "$kind" = com ]; then
    # shellcheck disable=SC2086 # several words
    "$image" $options -o "$output" "$tmp/$first.ihx"
else
    link "$second"
    # shellcheck disable=SC2086
    "$image" $options -o "$output" "$tmp/$first.ihx" "$tmp/$second.ihx"
fi
