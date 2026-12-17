# Debian's riscv64 toolchain also ships RV32 multilibs.
CROSS ?= riscv64-unknown-elf-
CC := $(CROSS)gcc
OBJCOPY := $(CROSS)objcopy
OBJDUMP := $(CROSS)objdump
ARCH := -march=rv32im_zicsr_zifencei -mabi=ilp32 -mno-relax
CFLAGS := -std=c11 -O2 -g -ffreestanding -Wall -Wextra -Werror
CPPFLAGS := -Iinclude
PROGRAM ?= hello_world
OUT := build/$(PROGRAM)

# Compile the entire small image together so each example gets its own map.
SOURCES := startup/crt0.S drivers/uart.c drivers/console.c examples/$(PROGRAM)/main.c
LINK := -nostdlib -T startup/linker.ld -Wl,-Map,$(OUT).map

.PHONY: all disasm
all: $(OUT).elf $(OUT).bin

$(OUT).elf: $(SOURCES) $(wildcard include/*.h) startup/linker.ld Makefile
	mkdir -p $(@D)
	$(CC) $(ARCH) $(CPPFLAGS) $(CFLAGS) $(LINK) $(SOURCES) -lgcc -o $@

# The boot port receives consecutive little-endian words, without ELF headers.
$(OUT).bin: $(OUT).elf
	$(OBJCOPY) -O binary $< $@

disasm: $(OUT).elf
	$(OBJDUMP) -d -S $<
