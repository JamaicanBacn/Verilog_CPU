#include "console.h"

// Volatile operands keep the compiler from folding the RV32M operations.
static volatile int a = -12345, b = 37;

int main(void)
{
    int product = a * b;
    int quotient = a / b;
    int remainder = a % b;
    printf("%s: %d %d %d\n", "RV32M", product, quotient, remainder);
    printf("%d %u %x %%\n", -2147483647 - 1, 4294967295u, 0xdeadbeefu);
    return product != -456765 || quotient != -333 || remainder != -24;
}
