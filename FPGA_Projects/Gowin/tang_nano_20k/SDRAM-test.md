# Full SDRAM test on the Tang Nano 20K

On December 15, 2026 the physical FPGA ran [SdramTest.sv](SdramTest.sv) at 27 MHz. [Captured COM4 output](sdram-results.txt) contains all twelve reports. Each reports 0x00200000 completed read comparisons and zero errors. Total coverage was 25,165,824 comparisons (96 MiB read) and 25,165,824 write transactions. Four passes write one lane only, so the data actually written totals 72 MiB.

The test replaces the CPU with a hardware sequencer using the same Memory_Controller, SDRAM RTL, pin assignments and timing constraints. Every sweep writes all 2,097,152 words before checking them from 0x000000 to 0x7FFFFC inclusive. Word index bits 20–19 select the bank, 18–8 the row and 7–0 the column. The last word covers bytes through 0x7FFFFF. A controller error stops the sequencer. A partial log cannot establish a pass.

| Phase | What was checked | Mismatches |
|---|---|---:|
| 0, 1 | Every bit low, then every bit high | 0 |
| 2, 3 | Alternating 0xAAAAAAAA and 0x55555555 | 0 |
| 4, 5 | One hot bit selected by word index modulo 32, then its inverse | 0 |
| 6, 7 | Inverted unique address signature, then normal signature with a two-second refresh-only interval before reading | 0 |
| 8, 9, A, B | Invert byte lanes 0, 1, 2 and 3 cumulatively. Each store drives opposite data on all lanes. Check the entire word including masked lanes | 0 |

Every UART line starts with M and a hexadecimal phase digit. The five following eight-digit hexadecimal fields are completed reads, mismatch count, first bad byte address, expected word and observed word. The last three are zero when no mismatch occurred. The diagnostic bitstream SHA-256 was `E2A49FE34C239CE7EAC09FA1849FD2BE5936FB28F7AB7E72F9A7E268962AAB9A`.

## Reproduce

**Destructive to all volatile SDRAM contents.** Use a dedicated board and SRAM programming only. Save any data you need first. In PowerShell from this directory, using Gowin 1.9.12.03 with gw_sh.exe on PATH, run

```powershell
New-Item -ItemType Directory -Force build/sdram-test | Out-Null
Push-Location build/sdram-test
try { gw_sh.exe ../../sdram-test.tcl } finally { Pop-Location }
```

Check setup and hold in the generated timing report before loading `build/sdram-test/impl/pnr/sdram_test.fs`. Open the serial terminal at 115200 8N1 before programming. Leave both buttons released. Either button restarts the test. LED 5 latches failures and LED 4 marks completion. Require all twelve lines in order with the correct counts and no errors. Reload the normal CPU image from `build/impl/pnr/md32.fs` afterward.

The actual run used SRAM Program without programmer readback. The restored CPU printed `MD32 SDRAM OK KEY2=0`. These results cover one board at one operating point. They do not characterize temperature, voltage margins, every possible access sequence or long-term reliability.
