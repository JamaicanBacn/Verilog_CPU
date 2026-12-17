#pragma once
#include <algorithm>
#include <cstdint>
#include <cstring>
#include <elf.h>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>

namespace image {
constexpr uint32_t ram_size = 8 * 1024 * 1024;
constexpr uint32_t exit_address = ram_size - 4;
using Bytes = std::vector<uint8_t>;

// Copy instead of casting unaligned file bytes to host structures.
template<class T>
T header(const Bytes& file, size_t offset) {
    if (offset > file.size() || sizeof(T) > file.size() - offset)
        throw std::runtime_error("truncated ELF header");
    T value;
    std::memcpy(&value, file.data() + offset, sizeof value);
    return value;
}

inline Bytes unpack(const Bytes& file) {
    const auto elf = header<Elf32_Ehdr>(file, 0);
    if (std::memcmp(elf.e_ident, ELFMAG, SELFMAG) ||
        elf.e_ident[EI_CLASS] != ELFCLASS32 || elf.e_ident[EI_DATA] != ELFDATA2LSB ||
        elf.e_machine != EM_RISCV || elf.e_type != ET_EXEC || elf.e_entry != 0 ||
        elf.e_phentsize != sizeof(Elf32_Phdr) || elf.e_ehsize != sizeof(Elf32_Ehdr) ||
        elf.e_flags & (EF_RISCV_RVC | EF_RISCV_FLOAT_ABI | EF_RISCV_RVE))
        throw std::runtime_error("expected a little-endian RV32 soft-float ELF executable at zero");

    // The boot port streams consecutive words starting at zero. Reconstruct
    // loadable segments only, filling holes and BSS with zeros.
    Bytes ram;
    bool reset_code = false;
    for (unsigned i = 0; i < elf.e_phnum; ++i) {
        auto seg = header<Elf32_Phdr>(file, elf.e_phoff + size_t(i) * sizeof(Elf32_Phdr));
        if (seg.p_type != PT_LOAD) continue;
        if (seg.p_paddr != seg.p_vaddr || seg.p_paddr > exit_address ||
            seg.p_memsz > exit_address - seg.p_paddr || seg.p_filesz > seg.p_memsz ||
            seg.p_offset > file.size() || seg.p_filesz > file.size() - seg.p_offset)
            throw std::runtime_error("invalid ELF load segment");
        if (!seg.p_memsz) continue;
        if (!seg.p_paddr && (seg.p_flags & PF_X) && seg.p_filesz >= 4)
            reset_code = true;
        ram.resize(std::max(ram.size(), size_t(seg.p_paddr) + seg.p_memsz));
        std::copy_n(file.begin() + seg.p_offset, seg.p_filesz, ram.begin() + seg.p_paddr);
    }
    if (!reset_code) throw std::runtime_error("no executable segment at reset");
    return ram;
}

inline std::vector<uint32_t> load(const std::string& path) {
    std::ifstream input(path, std::ios::binary | std::ios::ate);
    if (!input) throw std::runtime_error("cannot open " + path);
    const auto length = input.tellg();
    if (length <= 0 || length > 64 * 1024 * 1024)
        throw std::runtime_error("empty or oversized image file");
    Bytes bytes(static_cast<size_t>(length));
    input.seekg(0);
    if (!input.read(reinterpret_cast<char*>(bytes.data()), length))
        throw std::runtime_error("image read failed");
    if (path.size() < 4 || path.substr(path.size() - 4) != ".bin")
        bytes = unpack(bytes);
    if (bytes.size() > exit_address) throw std::runtime_error("image exceeds usable SDRAM");
    std::vector<uint32_t> words((bytes.size() + 3) / 4);
    for (size_t i = 0; i < bytes.size(); ++i)
        words[i / 4] |= uint32_t(bytes[i]) << (8 * (i % 4));
    return words;
}
} // namespace image
