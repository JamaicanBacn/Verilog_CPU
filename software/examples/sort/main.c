#include "console.h"

// Initialized, writable SDRAM data. Include negative and duplicate keys.
static int values[] = {42, -5, 3, 0, 3, 17, -21};
static volatile int scratch[7];

int main(void)
{
    // The scratch array must start zeroed before any C code writes it.
    for (unsigned i = 0; i < 7; ++i) {
        if (scratch[i] != 0)
            return 2;
        unsigned j = i;
        while (j && scratch[j - 1] > values[i]) {
            scratch[j] = scratch[j - 1];
            --j;
        }
        scratch[j] = values[i];
    }

    for (unsigned i = 0; i < 7; ++i)
        printf("%d%c", scratch[i], i == 6 ? '\n' : ' ');
    return 0;
}
