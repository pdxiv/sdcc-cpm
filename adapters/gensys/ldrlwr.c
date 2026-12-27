/*
 * The part of GENSYS that is not PL/M: LdRl and FxWr, which the original has in the
 * assembler file LDRLWR.ASM. This is a new version with the same interface and results.
 *
 * LdRl reads an SPR, RSP or BRS file behind its header into sctbfr and relocates it for the
 * page in offset. FxWr writes it to MPM.SYS from the last record to the first, because the
 * loader reads that file downwards in memory.
 */
#include <stdint.h>

extern void mon1(uint8_t func, uint16_t info);
extern uint8_t mon2(uint8_t func, uint16_t info);

/* PUBLIC in GENSYS */
extern uint8_t fcbin[33];
extern uint8_t fcbout[36];
extern uint8_t sctbfr[];
extern uint8_t offset;  /* the page */
extern uint16_t prgsiz; /* bytes of the program; its bit map follows */
extern uint16_t bufsiz; /* bytes that it wants behind itself */

enum { RESET = 0, PRINT = 9, RECORD = 128, READ = 20, WRITE = 21, SET_BUFFER = 26 };
enum { FAILED = 0xFF };

static uint8_t *last;  /* the last record of the program */
static uint8_t count;  /* of its records */
static uint8_t bits[RECORD];

static uint8_t read(uint8_t *record)
{
    mon1(SET_BUFFER, (uint16_t)record);
    return mon2(READ, (uint16_t)fcbin);
}

/*
 * A failed write ends GENSYS with the message that its own writes give. The original returns
 * without a word, so that a system file with missing records looks finished, or it crashes
 * if one of the records of zeros fails (MIG-0036).
 */
static void write(const uint8_t *record)
{
    mon1(SET_BUFFER, (uint16_t)record);
    if (mon2(WRITE, (uint16_t)fcbout) != 0) {
        mon1(PRINT, (uint16_t)"Disk write error$");
        mon1(RESET, 0);
    }
}

uint8_t ldrl(void)
{
    const uint8_t *map = sctbfr + prgsiz;
    const uint8_t *end;
    uint8_t marks = 0;

    count = (uint8_t)((uint16_t)(prgsiz + RECORD - 1) / RECORD);
    last = sctbfr;
    for (uint8_t left = count;; last += RECORD) {
        if (read(last) != 0) {
            return FAILED;
        }
        if (--left == 0) {
            break;
        }
    }
    end = last + RECORD;
    mon1(SET_BUFFER, (uint16_t)bits);
    for (uint16_t i = 0; i != prgsiz; i++) {
        if ((i & 7) == 0) {
            if (map == end) {
                if (mon2(READ, (uint16_t)fcbin) != 0) {
                    return FAILED;
                }
                map = bits;
                end = bits + RECORD;
            }
            marks = *map++;
        }
        if (marks & 0x80) { /* the high byte of an address */
            sctbfr[i] += offset;
        }
        marks <<= 1;
    }
    return 0;
}

void fxwr(void)
{
    uint8_t *record = last + RECORD;

    for (uint8_t i = 0; i < RECORD; i++) {
        record[i] = 0;
    }
    if (bufsiz != 0) { /* zeros, in whole pages */
        for (uint8_t left = (uint8_t)((uint16_t)(bufsiz + 0xFF) >> 8) * 2; left != 0; left--) {
            write(record);
        }
    }
    if (count & 1) { /* an even number of records */
        count++;
    } else {
        record -= RECORD;
    }
    for (; count != 0; count--, record -= RECORD) {
        write(record);
    }
}
