#ifndef MD32_UART_H
#define MD32_UART_H

// Blocking output. Strings are sent verbatim, without an implicit newline.
void uart_flush(void);
void uart_putchar(char byte);
void uart_puts(const char *text);

#endif
