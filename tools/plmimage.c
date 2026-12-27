/*
 * Make a CP/M or MP/M program file from what SDCC's linker wrote.
 *
 *   one file, linked at 0100H        -> .COM
 *   two, linked at 0100H and 0200H   -> .PRL
 *   two, linked at 0 and 0100H       -> .RSP and .BRS, with -b 0
 *
 * The linker puts the values of variables behind the program (-i). They are moved into the
 * variables here, so that the program needs no code for it.
 *
 * A .PRL file can be loaded at any page. It has a header of 256 bytes with the size of
 * the program at 1 and the memory it wants behind itself at 4, then the program as
 * linked first, then one bit for each of its bytes, highest bit first: set if the
 * page must be added. These are the bytes that differ between the two links.
 */
#include <errno.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { PAGE = 0x100, SPACE = 0x10000, HEADER = 256, RECORD = 128, STACK_POINTER = 2 };

struct image {
    const char *name;
    unsigned char bytes[SPACE];
    bool present[SPACE];
};

static struct image links[2];
static unsigned long base = 0x100; /* where the first link has the start of the program */
static unsigned long end;          /* behind the program, also in the first link */
static struct { unsigned long from, to, length; } values;
static unsigned char contents[HEADER + SPACE + SPACE / 8 + RECORD];

static void fail(const char *name, const char *what)
{
    fprintf(stderr, "plmimage: %s: %s\n", name, what);
    exit(EXIT_FAILURE);
}

static void usage(void)
{
    fputs("usage: plmimage [-m BYTES] -e END -o FILE.com AT100.ihx\n"
          "       plmimage [-m BYTES] -e END -o FILE.prl AT100.ihx AT200.ihx\n"
          "  -e END    the address behind the program as linked at 0100H\n"
          "  -m BYTES  memory wanted behind the program, for a .prl file\n"
          "  -b BASE   the address of the first link; the second is 0100H higher\n"
          "  -i FROM,TO,LENGTH  move the values of the variables\n"
          "  -s TOP    move the stack of a .brs file, to end at TOP\n",
          stderr);
    exit(2);
}

/* A number from 0 to 65535, in C notation. */
static unsigned long number(const char *text)
{
    char *end;
    unsigned long value;

    errno = 0;
    value = strtoul(text, &end, 0);
    if (*text < '0' || *text > '9' || *end != '\0' || errno != 0 || value >= SPACE) {
        fprintf(stderr, "plmimage: '%s' is not a number from 0 to 65535\n", text);
        exit(2);
    }
    return value;
}

static int hex_digit(int c)
{
    static const char digits[] = "0123456789ABCDEF";
    const char *found;

    if (c >= 'a' && c <= 'f') {
        c = c - 'a' + 'A';
    }
    found = c != '\0' ? strchr(digits, c) : NULL;
    return found != NULL ? (int)(found - digits) : -1;
}

static unsigned read_byte(FILE *file, const char *name, unsigned *sum)
{
    int high = hex_digit(fgetc(file));
    int low = high >= 0 ? hex_digit(fgetc(file)) : -1;
    unsigned value;

    if (low < 0) {
        fail(name, "not an Intel HEX file");
    }
    value = (unsigned)high << 4 | (unsigned)low;
    *sum = (*sum + value) & 0xFF;
    return value;
}

/* Three numbers with commas between them. */
static void read_values(const char *text)
{
    unsigned long *const parts[3] = {&values.from, &values.to, &values.length};
    char part[3][8];

    if (sscanf(text, "%7[^,],%7[^,],%7[^,]", part[0], part[1], part[2]) != 3) {
        usage();
    }
    for (int i = 0; i < 3; i++) {
        *parts[i] = number(part[i]);
    }
}

/* Where to keep the byte at this offset, or -1 if it does not belong to the program. */
static long place(unsigned long offset)
{
    unsigned long from = values.from - base;

    if (offset >= from && offset - from < values.length) {
        offset += values.to - values.from;
    } else if (offset >= values.to - base && offset - (values.to - base) < values.length) {
        return -1;
    }
    return offset < end - base ? (long)offset : -1;
}

/* Read an Intel HEX file with a program for origin; keep it by the offset from there. */
static void read_link(struct image *image, const char *name, unsigned long origin)
{
    FILE *file = fopen(name, "r");
    bool ended = false;
    int c;

    image->name = name;
    if (file == NULL) {
        fail(name, strerror(errno));
    }
    while (!ended && (c = fgetc(file)) != EOF) {
        unsigned sum = 0;
        unsigned count;
        unsigned long address;
        unsigned type;

        if (c == '\n' || c == '\r') {
            continue;
        }
        if (c != ':') {
            fail(name, "not an Intel HEX file");
        }
        count = read_byte(file, name, &sum);
        address = (unsigned long)read_byte(file, name, &sum) << 8;
        address |= read_byte(file, name, &sum);
        type = read_byte(file, name, &sum);
        if (type > 1) {
            fail(name, "has records other than data and end");
        }
        for (; count > 0; count--, address++) {
            unsigned value = read_byte(file, name, &sum);
            long at = address >= origin ? place(address - origin) : -1;

            if (at < 0) {
                fail(name, "has bytes outside the program");
            }
            if (image->present[at]) {
                fail(name, "has two values for one address");
            }
            image->bytes[at] = (unsigned char)value;
            image->present[at] = true;
        }
        read_byte(file, name, &sum);
        if (sum != 0) {
            fail(name, "wrong checksum");
        }
        ended = type == 1;
    }
    if (ferror(file)) {
        fail(name, strerror(errno));
    }
    if (!ended) {
        fail(name, "incomplete: it has no end record");
    }
    fclose(file);
}

static unsigned get_word(const struct image *image, size_t offset)
{
    return image->bytes[offset] | (unsigned)image->bytes[offset + 1] << 8;
}

static void set_word(struct image *image, size_t offset, unsigned value)
{
    image->bytes[offset] = (unsigned char)(value & 0xFF);
    image->bytes[offset + 1] = (unsigned char)(value >> 8);
    image->present[offset] = image->present[offset + 1] = true;
}

/*
 * The system starts a .BRS file with the stack pointer at offset 2; the stack holds the
 * address where the process begins. This gives it a stack that ends at top instead.
 */
static void move_stack(struct image *image, unsigned long origin, unsigned long top)
{
    unsigned long old = get_word(image, STACK_POINTER);

    if (old < origin || old - origin + 2 > end - base || top < base + 2 || top > end ||
        !image->present[old - origin]) {
        fail(image->name, "has no stack with the address of the process at offset 2");
    }
    set_word(image, top - base - 2, get_word(image, old - origin));
    set_word(image, STACK_POINTER, (unsigned)(top - base + origin - 2));
}

/* Returns the size of the .PRL file's contents. */
static size_t make_prl(size_t size, unsigned long memory)
{
    unsigned char *map = contents + HEADER + size;

    contents[1] = (unsigned char)(size & 0xFF);
    contents[2] = (unsigned char)(size >> 8);
    contents[4] = (unsigned char)(memory & 0xFF);
    contents[5] = (unsigned char)(memory >> 8);
    memcpy(contents + HEADER, links[0].bytes, size);
    for (size_t i = 0; i < size; i++) {
        unsigned moved = (links[1].bytes[i] - links[0].bytes[i]) & 0xFFu;

        if (links[0].present[i] != links[1].present[i] || moved > 1) {
            fprintf(stderr,
                    "plmimage: %s: the byte at 0%lXH cannot be moved with the program; "
                    "only the high byte of an address can\n",
                    links[1].name, (unsigned long)i + base + PAGE);
            exit(EXIT_FAILURE);
        }
        if (moved != 0) {
            map[i / 8] |= (unsigned char)(0x80 >> i % 8);
        }
    }
    return HEADER + size + (size + 7) / 8;
}

static void write_file(const char *name, const unsigned char *bytes, size_t size)
{
    FILE *file = fopen(name, "wb");
    bool written;

    if (file == NULL) {
        fail(name, strerror(errno));
    }
    written = fwrite(bytes, 1, size, file) == size;
    if (fclose(file) != 0 || !written) {
        remove(name);
        fail(name, "cannot be written");
    }
}

int main(int argc, char **argv)
{
    const char *output = NULL;
    unsigned long memory = 0;
    unsigned long top = 0;
    int i;
    size_t size;

    for (i = 1; i < argc && argv[i][0] == '-'; i += 2) {
        if (i + 1 == argc || argv[i][1] == '\0' || argv[i][2] != '\0') {
            usage();
        }
        switch (argv[i][1]) {
        case 'e': end = number(argv[i + 1]); break;
        case 'b': base = number(argv[i + 1]); break;
        case 'i': read_values(argv[i + 1]); break;
        case 's': top = number(argv[i + 1]); break;
        case 'm': memory = number(argv[i + 1]); break;
        case 'o': output = argv[i + 1]; break;
        default: usage();
        }
    }
    if (values.length != 0 && (values.from < base || values.to < base)) {
        usage();
    }
    if (output == NULL || end <= base || argc - i < 1 || argc - i > 2 ||
        (argc - i == 1 && memory != 0)) {
        usage();
    }
    for (int k = 0; k < argc - i; k++) {
        read_link(&links[k], argv[i + k], base + (unsigned long)k * PAGE);
        if (top != 0) {
            move_stack(&links[k], base + (unsigned long)k * PAGE, top);
        }
    }
    size = end - base;
    if (argc - i == 1) {
        memcpy(contents, links[0].bytes, size);
    } else {
        size = make_prl(size, memory);
    }
    write_file(output, contents, (size + RECORD - 1) / RECORD * RECORD);
    return EXIT_SUCCESS;
}
