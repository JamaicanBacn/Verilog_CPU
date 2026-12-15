#ifndef MD32_PLATFORM_H
#define MD32_PLATFORM_H

// Default CPU_top map. Override UART_BASE if the board relocates the UART.
#ifndef UART_BASE
#define UART_BASE 0x10000000u
#endif

#define GPIO_BASE (UART_BASE + 0x1000u)

#endif
