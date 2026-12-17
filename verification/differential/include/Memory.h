#pragma once
#include "Image.h"

constexpr uint32_t uart_data = 0x10000000;
constexpr uint32_t uart_status = uart_data + 4;

// Each machine gets its own zero-filled RAM. Only the initial image is shared.
struct Memory {
    std::vector<uint32_t> words;
    explicit Memory(const std::vector<uint32_t>& program) : words(program) {
        words.resize(image::ram_size / 4);
    }
    uint32_t read(uint32_t address) const {
        if (address < image::ram_size) return words[address / 4];
        return address == uart_status ? 1 : 0; // Always ready for TX.
    }
};
