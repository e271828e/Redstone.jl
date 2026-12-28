/* spin <seconds>: one busy process, a single thread that computes and never sleeps. The alarm ends it if its parent died. */
#include <stdlib.h>
#include <unistd.h>
int main(int argc, char **argv) {
    volatile unsigned long x = 0;
    alarm(argc > 1 ? (unsigned)atoi(argv[1]) : 60);
    for (;;) x++;
}
