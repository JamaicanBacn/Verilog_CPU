#include "console.h"
#include "platform.h"

// Use one word in each SDRAM bank, outside the small boot image and stack.
int main(void)
{
    volatile unsigned *const gpio = (volatile unsigned *)GPIO_BASE;
    for (unsigned bank = 0; bank < 4; ++bank) {
        volatile unsigned *p = (volatile unsigned *)(0x100000u + (bank << 21));
        *p = 0xa55a0000u + bank;
    }
    for (unsigned bank = 0; bank < 4; ++bank) {
        volatile unsigned *p = (volatile unsigned *)(0x100000u + (bank << 21));
        if (*p != 0xa55a0000u + bank) {
            puts("SDRAM failed");
            return 1;
        }
    }

    // Take over LED 0 and show a snapshot of the second button.
    gpio[0] = gpio[1] & 1u;
    gpio[2] = 1u;
    printf("MD32 SDRAM OK KEY2=%u\r\n", gpio[0]);
    return gpio[2] != 1u;
}
