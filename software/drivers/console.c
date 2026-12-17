#include "console.h"
#include "uart.h"
#include <stdarg.h>

int putchar(int c)
{
    uart_putchar((char)c);
    return (unsigned char)c;
}

int puts(const char *text)
{
    uart_puts(text);
    return putchar('\n');
}

static int number(unsigned value, unsigned base)
{
    // Ten decimal digits suffice for every 32-bit unsigned value.
    char digits[10];
    int n = 0;
    do {
        digits[n++] = "0123456789abcdef"[value % base];
        value /= base;
    } while (value);
    for (int i = n; i > 0; --i)
        putchar(digits[i - 1]);
    return n;
}

int printf(const char *format, ...)
{
    va_list args;
    va_start(args, format);
    int count = 0;
    while (*format) {
        char c = *format++;
        if (c != '%') {
            putchar(c);
            ++count;
            continue;
        }
        switch (*format++) {
        case '%': putchar('%'); ++count; break;
        case 'c': putchar(va_arg(args, int)); ++count; break;
        case 's': {
            const char *s = va_arg(args, const char *);
            while (*s) {
                putchar(*s++);
                ++count;
            }
            break;
        }
        case 'd': {
            int value = va_arg(args, int);
            if (value < 0) {
                putchar('-');
                ++count;
            }
            // Unsigned subtraction also handles INT_MIN.
            count += number(value < 0 ? 0u - (unsigned)value : (unsigned)value, 10);
            break;
        }
        case 'u': count += number(va_arg(args, unsigned), 10); break;
        case 'x': count += number(va_arg(args, unsigned), 16); break;
        default:
            va_end(args);
            return -1;
        }
    }
    va_end(args);
    return count;
}
