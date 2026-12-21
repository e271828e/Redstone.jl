// gcstamp.c: stamps the start and the end of each collection from Julia's collector
// callbacks, in C, since a Julia callback would wait at a safepoint for the collection
// it runs inside. The clock is the one `time_ns()` reads, handed in by the caller.
#include <stdint.h>
#define CAP 65536
static uint64_t (*clk)(void);
static uint64_t pre[CAP], post[CAP];
static int npre, npost;
void gcstamp_reset(uint64_t (*f)(void)) { clk = f; npre = 0; npost = 0; }
void gcstamp_pre(int full) { if (npre < CAP) pre[npre] = clk(); npre++; }
void gcstamp_post(int full) { if (npost < CAP) post[npost] = clk(); npost++; }
int gcstamp_npre(void) { return npre; }
int gcstamp_npost(void) { return npost; }
uint64_t *gcstamp_pres(void) { return pre; }
uint64_t *gcstamp_posts(void) { return post; }
