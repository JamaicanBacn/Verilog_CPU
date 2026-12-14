#ifndef MD32_CONSOLE_H
#define MD32_CONSOLE_H

// Freestanding subset. No field widths, precision or length modifiers.
int putchar(int c);
int puts(const char *text);
int printf(const char *format, ...) __attribute__((format(printf, 1, 2)));

#endif
