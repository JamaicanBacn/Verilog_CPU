#include "console.h"

// Force actual recursive calls so the test exercises stack frames and JALR.
static __attribute__((noinline)) unsigned fib(unsigned n)
{
    if (n < 2)
        return n;
    return fib(n - 1) + fib(n - 2);
}

int main(void)
{
    unsigned value = fib(12);
    printf("fib(12) = %u\n", value);
    return value != 144;
}
