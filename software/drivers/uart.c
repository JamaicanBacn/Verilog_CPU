#include <stdint.h>
#include "platform.h"
#include "uart.h"

// Volatile keeps every status poll and data transfer visible on the bus.
#define UART_DATA     (*(volatile uint32_t *)(UART_BASE + 0u))
#define UART_STATUS   (*(volatile uint32_t *)(UART_BASE + 4u))
#define UART_TX_READY (1u << 0)

void uart_flush(void)
{
    while ((UART_STATUS & UART_TX_READY) == 0) {
        // Wait for the previous frame to finish.
    }
}

void uart_putchar(char byte)
{
    uart_flush();
    UART_DATA = (uint8_t)byte;
}

void uart_puts(const char *text)
{
    while (*text != '\0') {
        uart_putchar(*text++);
    }
}
