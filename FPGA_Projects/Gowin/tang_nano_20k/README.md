# MD32 on the Tang Nano 20K

The Tcl project targets GW2AR-18C (GW2AR-LV18QN88C8/I7, JTAG ID 0x0000081B). It uses the 27 MHz oscillator directly, a synchronous reset sequencer, the built-in SDRAM pads and the onboard USB serial bridge. The original eight-word CPU_rom_top smoke test remains available separately.

## Open in Gowin IDE

Choose **File > Open Project** and select [build/MD32.gprj](build/MD32.gprj). The project uses [process settings](build/impl/MD32_process_config.json) for BoardTop and SystemVerilog 2017. Both files are tracked. Keep them when cleaning generated outputs.

On a fresh checkout, first run `make fpga-image PROGRAM=board` from the repository root in Debian WSL. This creates the two local ROM inputs, `build/image.vh` and `build/boot.hex`. Regenerate them to change firmware, then rerun synthesis and place-and-route. The IDE and command-line builds share outputs, so run one at a time.

## Build in Debian WSL

Keep the checkout on a Windows drive. Install the [software dependencies](../../../software/README.md) and Gowin EDA on Windows. From the repository root run one of the following.

```sh
make board-test                      # Verilator, no Gowin installation needed
make fpga-image PROGRAM=board        # generate the ROM files only
make fpga PROGRAM=hello_world        # build an FPGA bitstream with Hello World
make fpga PROGRAM=board              # build the SDRAM and button diagnostic
```

Set `GW_SH` to the WSL path of gw_sh.exe if the installation is outside /mnt/c/Gowin. The build invokes [build.tcl](build.tcl) from the generated build directory. [image.py](image.py) packs little-endian words, pads a partial word with zeros and rejects empty images and images over the chosen 16 KiB ROM budget. Firmware runs from SDRAM after the loader copies the ROM. The linked stack and BSS do not consume ROM space.

Each build replaces the previous output. Use only a successful build. The bitstream is `build/impl/pnr/md32.fs`. Check `build/build.log`, `md32.rpt.txt`, `md32.pin.html` and `md32.tr.html` in the build and PnR directories. The Python wrapper checks for both clocks, zero violated endpoints and a nonempty bitstream.

## Board bring-up

1. Connect one Tang Nano 20K by USB. Confirm the device and serial port in Windows. Open its terminal at 115200 baud, 8 data bits, no parity, one stop bit and no flow control.
2. In Gowin Programmer choose GW2AR-18C and SRAM Program and Verify with the generated file. Alternatively run `./FPGA_Projects/Gowin/tang_nano_20k/program.ps1 -Confirm` from PowerShell at the repository root. If readback fails, use SRAM Program or pass `-SkipReadback` and verify operation over UART. This loads volatile SRAM. Power cycling restores the previous flash image.
3. Both buttons measure low at rest and high when pressed. Hold S1 (pin 88) to reset and release it to boot. S2 (pin 87) is sampled once during startup. With the board diagnostic expect `MD32 SDRAM OK KEY2=0`. Hold KEY2 through another KEY1 reset and expect `MD32 SDRAM OK KEY2=1`. This checks one word per bank, not all 8 MiB. Check the UART message as well as the LEDs.
4. For the separate Hello World image expect `Hello, World!`. After main returns the CPU stays in the startup loop.

LEDs 0–5 are active low and normally show heartbeat, SDRAM initialized, loader handoff, retirement activity, TX activity and fatal fault. The last two activity indicators are stretched for visibility. GPIO direction bits select software control per LED. The diagnostic overrides LED 0 with the sampled KEY2 state. A fatal fault always lights LED 5.

## Constraints and measured results

[Pin assignments](pins.cst) follow the [Sipeed schematic](https://dl.sipeed.com/fileList/TANG/Nano_20K/2_Schematic/Tang_Nano_20K_3850_Schematics.pdf#page=2). Gowin binds the fixed SiP SDRAM pads by port name. [Timing constraints](timing.sdc) model the inverted SDRAM clock and the [EM638325 timing table, page 20](../../../docs/datasheets/SDRAM/EM638325-rev3.2.pdf). External buttons and RX enter synchronizers. LED and UART outputs have no synchronous external capture clock.

| Gowin 1.9.12.03 build | Logic | Registers | Block RAM | Worst setup | Worst hold |
| --- | ---: | ---: | ---: | ---: | ---: |
| Original CPU_rom_top, internal baseline | 6151 | 2338 | 0 | — | — |
| BoardTop, Hello World (previous target) | 6327 | 2447 | 1 | 0.811 ns | 0.337 ns |
| BoardTop, GW2AR-18C diagnostic | 6448 | 2491 | 1 | 0.408 ns | 0.319 ns |

The diagnostic used 32% of logic, 16% of registers and 1 of 46 BSRAM blocks. Gowin reported 41.056 MHz for internal sys_clk paths. Keep the design at 27 MHz. The tightest setup path runs from reset release to SDRAM data mask DQM3. PR1014 warns about generic routing on the clock input even though the distribution network uses a primary clock. Both clocks met the supplied constraints. The hardware diagnostic printed `MD32 SDRAM OK KEY2=1` and `MD32 SDRAM OK KEY2=0` over UART after separate S1 resets. Extended SDRAM reliability remains untested. CI runs the board simulation, not proprietary place-and-route.
