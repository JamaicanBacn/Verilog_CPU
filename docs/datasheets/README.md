# Datasheets and specifications

These local copies match the publisher revisions linked in the RTL headers. Page numbers below refer to the PDF viewer's page count.

## SDRAM

- [Etron EM638325 Rev. 3.2](SDRAM/EM638325-rev3.2.pdf) covers the geometry on page 1, command truth table on page 6, mode bits on page 13, refresh on page 16, data masks on page 17, and timing and power-up on pages 20–21. [Publisher PDF](https://etron.com/wp-content/uploads/2022/04/EM638325_Rev-3.2.pdf)

## Board

- [Sipeed Tang Nano 20K V1.3](Boards/Tang-Nano-20K-v1.3.pdf) describes the board, FPGA, SDRAM capacity, and pinout. [Publisher PDF](https://dl.sipeed.com/fileList/TANG/Nano_20K/1_Datasheet/Sipeed%20Tang%20nano%2020K%20Datasheet%20V1.3-en_US.pdf)

## RISC-V

- [Volume I — Unprivileged Architecture, 20240411](RISC-V/RISC-V-Unprivileged-20240411.pdf) covers the register and instruction formats from page 40, loads and stores from page 50, CSR instructions from page 65, and the RV32I and M instruction encodings on pages 573–575. [Official HTML](https://docs.riscv.org/reference/isa/v20240411/unpriv/unpriv-index.html)
- [Volume II — Privileged Architecture, 20240411](RISC-V/RISC-V-Privileged-20240411.pdf) covers CSR addresses from page 17, `misa` on page 27, `mstatus` on pages 31–32, counters from page 45, exception codes on page 49, and machine-mode system instructions on pages 56–57. [Official HTML](https://docs.riscv.org/reference/isa/v20240411/priv/priv-index.html)

## CPU memory port

The CPU-to-SDRAM port is defined by this project. [MemoryAccess.v](../../Single_Cycle/src/CPU/Memory/MemoryAccess.v) maps loads and stores to byte lanes, and [SDRAM.sv](../../Single_Cycle/src/CPU/Memory/SDRAM.sv) implements the request/response handshake and converts write strobes to the chip's data mask signals.
