# Following a word through MD32

This guide follows the RTL at commit `c32e0de`. Each numbered link opens the corresponding source lines. Related declarations, multiline expressions and closing statements are grouped. Read the sections in order for a boot-to-exception tour.

| Question | Start here |
|---|---|
| Where does the eight-word test come from? | [BootRom](#bootrom) |
| Which ROM delivered the C program on my board? | [ImageRom](#imagerom) |
| Who controls SDRAM during reset and upload? | [BootLoader](#bootloader) |
| How does a load reach GPIO or RAM? | [SystemBus](#systembus) |
| How does a failed operation get back to software? | [MachineTrap](#machinetrap) |

```text
CPU_rom_top → BootRom  ──┐  choose one source
BoardTop    → ImageRom ──┴→ BootLoader ──→ Memory_Controller → SDRAM
                                ↑
CPU_Core → instruction ─┐       │
         → data ────────┴→ SystemBus → peripheral selection → UART or GPIO
    ↑                         │
    └── MachineTrap ← errors ─┘
```

The boot source has a dedicated upload path. Once the loader enters RUN, it passes the RAM side of the system bus through to the controller. A program in SDRAM can then fetch an instruction, issue a data operation, and retire. [CPU_top](../MD32_CPU/src/CPU/Top/CPU_top.v) wires these pieces together. [CPU_Core](../MD32_CPU/src/CPU/Top/CPU_Core.v) sequences the stages and passes errors to MachineTrap.

## Reading the RTL

- **What happens continuously?** An `assign` or `always @*` describes combinational logic. Imagine physical wires, comparators and selectors. The order of separate blocks on the page does not schedule them in time.
- **What happens at an edge?** In `always @(posedge clk)`, a nonblocking assignment such as `index <= index + 1` reads old values and schedules an update. Two registers can therefore advance together without one accidentally seeing the other's new value.
- **What is a transaction?** The producer asserts valid and holds the payload. The consumer asserts ready. A transfer occurs on a rising edge with both true. Accepting a request and accepting its response are two separate transfers.
- **How do I read the syntax?** `a ? b : c` selects b if a is true, otherwise c. `{a,b}` joins bits with a at the high end. `[31:0]` denotes 32 bits. `4'b0100` is four binary bits. `32'h1000` is a 32-bit hexadecimal number. A leading backtick marks a preprocessor directive or macro.
- **What is a word?** Four bytes. Word number 3 occupies byte addresses 12 through 15. A strobe bit selects one of these byte lanes.

## BootRom

[Open BootRom.v](../MD32_CPU/src/CPU/Control/BootRom.v)

| Lines | What the circuit does |
|---|---|
| [1](../MD32_CPU/src/CPU/Control/BootRom.v#L1) | Import the eight encoded instructions from SdramSmokeProgram.vh. |
| [3–4](../MD32_CPU/src/CPU/Control/BootRom.v#L3-L4) | This fixed ROM is instantiated by CPU_rom_top. It supplies a small self-test through the same interface as a host. |
| [5](../MD32_CPU/src/CPU/Control/BootRom.v#L5) | Rising edges advance the source. |
| [6](../MD32_CPU/src/CPU/Control/BootRom.v#L6) | Reset restarts the word sequence and suppresses both controls. |
| [7](../MD32_CPU/src/CPU/Control/BootRom.v#L7) | Ready is an input because BootLoader controls the pace. |
| [8](../MD32_CPU/src/CPU/Control/BootRom.v#L8) | Valid means the data word can be accepted. |
| [9](../MD32_CPU/src/CPU/Control/BootRom.v#L9) | The procedural output is declared reg. The complete combinational case below drives it without a storage element. |
| [10–11](../MD32_CPU/src/CPU/Control/BootRom.v#L10-L11) | Start requests CPU execution after the last upload. |
| [13](../MD32_CPU/src/CPU/Control/BootRom.v#L13) | Four bits represent indices 0–7 plus the start and finished states 8 and 9. |
| [15](../MD32_CPU/src/CPU/Control/BootRom.v#L15) | Advertise a word only for indices below eight and outside reset. |
| [16](../MD32_CPU/src/CPU/Control/BootRom.v#L16) | Index eight advertises start. It can stay high while the final SDRAM write finishes. |
| [18–20](../MD32_CPU/src/CPU/Control/BootRom.v#L18-L20) | Only a rising edge can change the index. Stalls therefore leave the word stable. |
| [21–22](../MD32_CPU/src/CPU/Control/BootRom.v#L21-L22) | Reset selects the first word. |
| [23–25](../MD32_CPU/src/CPU/Control/BootRom.v#L23-L25) | Count an accepted word or start. After the start, index nine makes both outputs false and the counter stops. |
| [27–29](../MD32_CPU/src/CPU/Control/BootRom.v#L27-L29) | A combinational lookup translates the current index into a machine instruction. Multiply the index by four to get its upload offset. |
| [30](../MD32_CPU/src/CPU/Control/BootRom.v#L30) | PC 0x00 executes addi x1,x0,0x100. Put the data address in x1. |
| [31](../MD32_CPU/src/CPU/Control/BootRom.v#L31) | PC 0x04 executes addi x2,x0,42. Put the reference value in x2. |
| [32](../MD32_CPU/src/CPU/Control/BootRom.v#L32) | PC 0x08 executes sw x2,0(x1). Store 42 at 0x100. |
| [33](../MD32_CPU/src/CPU/Control/BootRom.v#L33) | PC 0x0C executes lw x3,0(x1). Fetch the stored value into x3. |
| [34](../MD32_CPU/src/CPU/Control/BootRom.v#L34) | PC 0x10 executes bne x3,x2,+12. A mismatch jumps to 0x1C and skips the success write. |
| [35](../MD32_CPU/src/CPU/Control/BootRom.v#L35) | PC 0x14 executes sw x3,4(x1). Publish the readback at 0x104. A fresh write is the success signal. |
| [36](../MD32_CPU/src/CPU/Control/BootRom.v#L36) | Both 0x18 and 0x1C contain jal x0,0. Each loops on itself. The store distinguishes success from failure. |
| [37](../MD32_CPU/src/CPU/Control/BootRom.v#L37) | Outside the program return zero. Since valid is low this does not upload an extra instruction. |
| [38–41](../MD32_CPU/src/CPU/Control/BootRom.v#L38-L41) | Close the lookup and module. |

The [smoke program constants](../MD32_CPU/src/Macros/Boot/SdramSmokeProgram.vh) make the machine words readable. Index 2 supplies `0x0020A023`. BootLoader copies that number to SDRAM at offset 8. Only later does the CPU fetch and execute it, writing 42 to offset 0x100. Those are two distinct writes.

## ImageRom

[Open ImageRom.sv](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv)

| Lines | What the circuit does |
|---|---|
| [1–3](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L1-L3) | BoardTop uses this synchronous ROM instead of the fixed smoke program. |
| [4](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L4) | WORDS comes from the generated image.vh. One word is four bytes. |
| [5–6](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L5-L6) | FILE selects boot.hex. Gowin uses the contents to initialize block RAM. |
| [7](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L7) | The loader supplies ready. Reset restarts the source. |
| [8–10](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L8-L10) | Valid and start have the same handshake roles as BootRom. Data is registered. |
| [11](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L11) | Compute enough index bits for WORDS, keeping a minimum width of one even for a single word. |
| [12](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L12) | LAST is the final valid zero-based index, narrowed to the index width. |
| [13](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L13) | Allocate one 32-bit memory entry per program word. |
| [14](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L14) | Load the hexadecimal word list when the simulation starts or the FPGA image is built. No filesystem is needed on the FPGA. |
| [15](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L15) | The index selects the next ROM entry. |
| [16](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L16) | Loaded says the synchronous read has completed. Done says the last word has transferred. |
| [18–19](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L18-L19) | Each edge registers the value at the old index. A changed index cannot produce new data until the next edge. |
| [21](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L21) | Offer data only after a read and before completion. |
| [22](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L22) | After the last word hold start high. BootLoader accepts it once and keeps ready low in RUN. |
| [23–27](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L23-L27) | Reset index and both flags. A stale data register cannot transfer because valid is low. |
| [28–29](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L28-L29) | A successful handshake clears loaded, inserting a one-cycle pause for the next read. |
| [30–31](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L30-L31) | At the last index set done instead of incrementing past memory. |
| [32–33](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L32-L33) | Otherwise advance by one ROM word. BootLoader separately advances four byte addresses. |
| [34–35](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L34-L35) | With no transfer, mark the read available. While stalled the same index is reread. |
| [36–38](../FPGA_Projects/Gowin/tang_nano_20k/ImageRom.sv#L36-L38) | Close the clocked process and module. |

The board diagnostic used 344 words. `image.py` packs four little-endian bytes into each word. The first bytes `17 01 80 00` form `00800117` in boot.hex. The first ROM read primes data. At the next accepted edge the loader captures that word. On the following edge the ROM reads word 1 while valid is low, preventing a duplicate word 0. See [BoardTop](../FPGA_Projects/Gowin/tang_nano_20k/BoardTop.sv) and [the converter](../FPGA_Projects/Gowin/tang_nano_20k/image.py).

## BootLoader

[Open BootLoader.v](../MD32_CPU/src/CPU/Control/BootLoader.v)

| Lines | What the circuit does |
|---|---|
| [1](../MD32_CPU/src/CPU/Control/BootLoader.v#L1) | Pull in byte counts and write masks. The preprocessor substitutes them before synthesis. |
| [3–4](../MD32_CPU/src/CPU/Control/BootLoader.v#L3-L4) | This module chooses who drives the SDRAM request port. It does not decode the program. |
| [5](../MD32_CPU/src/CPU/Control/BootLoader.v#L5) | State changes at a rising clock edge. Reset takes effect at that edge. |
| [6](../MD32_CPU/src/CPU/Control/BootLoader.v#L6) | boot_valid offers a word. boot_start offers the command that ends loading. |
| [7](../MD32_CPU/src/CPU/Control/BootLoader.v#L7) | The offered word contains four bytes. Instructions and initialized C data look identical here. |
| [8](../MD32_CPU/src/CPU/Control/BootLoader.v#L8) | boot_ready tells the source it may transfer. boot_fault stays high after a failed write. |
| [10](../MD32_CPU/src/CPU/Control/BootLoader.v#L10) | The RAM output of SystemBus supplies a CPU request and read/write choice. |
| [11](../MD32_CPU/src/CPU/Control/BootLoader.v#L11) | SystemBus has already subtracted RAM_BASE. The loader sees a local byte offset and store value. |
| [12](../MD32_CPU/src/CPU/Control/BootLoader.v#L12) | One strobe per byte lane. For example 0100 enables bits 23–16. |
| [13](../MD32_CPU/src/CPU/Control/BootLoader.v#L13) | The loader can block CPU requests and hide boot write responses. |
| [14](../MD32_CPU/src/CPU/Control/BootLoader.v#L14) | The CPU side signals it can consume its response. |
| [16](../MD32_CPU/src/CPU/Control/BootLoader.v#L16) | Outgoing request and write flag go to Memory_Controller. |
| [17](../MD32_CPU/src/CPU/Control/BootLoader.v#L17) | Address and write data come from the current owner. |
| [18](../MD32_CPU/src/CPU/Control/BootLoader.v#L18) | This mask determines which bytes the controller writes. |
| [19](../MD32_CPU/src/CPU/Control/BootLoader.v#L19) | Ready accepts a request. Valid reports its result later. Error qualifies that result. |
| [20](../MD32_CPU/src/CPU/Control/BootLoader.v#L20) | Acknowledge the controller response. Read data bypasses this module in CPU_top because only the CPU reads. |
| [21](../MD32_CPU/src/CPU/Control/BootLoader.v#L21) | End of ports. The remaining signals are local. |
| [23](../MD32_CPU/src/CPU/Control/BootLoader.v#L23) | Two bits encode four mutually exclusive states. LOAD_WORD also accepts the start command. |
| [24](../MD32_CPU/src/CPU/Control/BootLoader.v#L24) | This flip-flop remembers the current state across cycles. |
| [25](../MD32_CPU/src/CPU/Control/BootLoader.v#L25) | The next free SDRAM byte address, not the CPU program counter. |
| [26](../MD32_CPU/src/CPU/Control/BootLoader.v#L26) | A continuously updated test of whether ownership has passed to the CPU. |
| [28](../MD32_CPU/src/CPU/Control/BootLoader.v#L28) | Both the loader and the controller must be ready. SDRAM initialization and refresh can stall upload. |
| [29](../MD32_CPU/src/CPU/Control/BootLoader.v#L29) | A failed write is visible until reset. CPU_top combines this with core_fault. |
| [31–32](../MD32_CPU/src/CPU/Control/BootLoader.v#L31-L32) | The CPU can already be requesting PC zero. It will see no acceptance until RUN. |
| [33](../MD32_CPU/src/CPU/Control/BootLoader.v#L33) | Pass controller readiness to the CPU only during RUN. |
| [34](../MD32_CPU/src/CPU/Control/BootLoader.v#L34) | Gate the response the same way. Otherwise the last upload acknowledgment could look like a fetched instruction. |
| [35](../MD32_CPU/src/CPU/Control/BootLoader.v#L35) | During RUN the bus acknowledges replies. During upload only WAIT_FOR_WRITE consumes them. |
| [37](../MD32_CPU/src/CPU/Control/BootLoader.v#L37) | Select the CPU request after handoff. Before handoff only a valid image word in LOAD_WORD creates a request. |
| [38](../MD32_CPU/src/CPU/Control/BootLoader.v#L38) | Uploads always write. A high write flag alone does nothing without a valid request. |
| [39](../MD32_CPU/src/CPU/Control/BootLoader.v#L39) | Choose CPU offset or sequential upload address. |
| [40](../MD32_CPU/src/CPU/Control/BootLoader.v#L40) | Choose CPU store data or ROM word. |
| [41](../MD32_CPU/src/CPU/Control/BootLoader.v#L41) | Preserve partial CPU stores. Upload all four bytes with mask 1111. |
| [43](../MD32_CPU/src/CPU/Control/BootLoader.v#L43) | Begin clocked next-state logic. Nonblocking assignments update together after the edge. |
| [44–46](../MD32_CPU/src/CPU/Control/BootLoader.v#L44-L46) | Reset prepares the first upload at local address zero. |
| [47–49](../MD32_CPU/src/CPU/Control/BootLoader.v#L47-L49) | In normal operation inspect the current state. Only accept a command when boot_ready is asserted. |
| [50–52](../MD32_CPU/src/CPU/Control/BootLoader.v#L50-L52) | A word wins if valid and start are both high. Enter WAIT_FOR_WRITE to prevent duplicate writes. |
| [53–55](../MD32_CPU/src/CPU/Control/BootLoader.v#L53-L55) | With no word pending, accepting start transfers ownership. The CPU can issue its first fetch in the next cycle. |
| [56](../MD32_CPU/src/CPU/Control/BootLoader.v#L56) | Wait as long as needed for the write acknowledgment. This state already drives response ready. |
| [57–58](../MD32_CPU/src/CPU/Control/BootLoader.v#L57-L58) | A controller error enters FAILED. The CPU remains blocked. |
| [59–63](../MD32_CPU/src/CPU/Control/BootLoader.v#L59-L63) | On success advance by four bytes and reopen the command port. The counter advances on completion, not merely on issue. |
| [64–66](../MD32_CPU/src/CPU/Control/BootLoader.v#L64-L66) | RUN and FAILED retain their values. No second upload is possible without reset. |
| [67–71](../MD32_CPU/src/CPU/Control/BootLoader.v#L67-L71) | Close the state selection, normal branch, clocked block and module. |

### Trace the last word

| Event | Before edge | What changes at the edge |
|---|---|---|
| Offer word 343 | LOAD_WORD, ready high, valid high | Local address 343 × 4 = 0x55C accepts the last word. Move to WAIT_FOR_WRITE. |
| Controller busy | WAIT_FOR_WRITE, response low | ImageRom holds start. CPU request ready stays low. |
| Successful response | WAIT_FOR_WRITE, response high | Advance address to 0x560 and return to LOAD_WORD. |
| Accept start | LOAD_WORD, ready high, valid low, start high | Enter RUN. No extra SDRAM write. |
| First fetch | RUN, controller ready | The waiting instruction request at RAM_BASE can transfer. |

The upload uses 0x560 bytes, or 1,376 bytes. Processing time can vary with SDRAM initialization and refresh. The phrase “next edge” means the next edge meeting the handshake condition.

## SystemBus

[Open SystemBus.sv](../MD32_CPU/src/CPU/Memory/SystemBus.sv)

| Lines | What the circuit does |
|---|---|
| [1–3](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L1-L3) | Two possible requesters share one outstanding transaction. Both devices receive local byte offsets. |
| [4](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L4) | RAM_BASE is the lowest address that can fetch or access memory. |
| [5](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L5) | 0x00800000 is a size of 8 MiB. At base zero the last byte is 0x007FFFFF. |
| [6](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L6) | IO_BASE is the address of the first UART register. |
| [7–8](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L7-L8) | Standalone IO_BYTES defaults to eight. CPU_top overrides it with 0x100C to include GPIO through offset 0x100B. |
| [9](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L9) | The bus tracks state on rising edges and cancels pending work on reset. |
| [11](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L11) | Indicate an instruction fetch. |
| [12](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L12) | Supply the instruction PC as a physical byte address. |
| [13](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L13) | Acknowledge the fetch separately from reporting a later response or error. |
| [14](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L14) | Return the fetched instruction. |
| [15](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L15) | The core can accept the fetch result. |
| [17](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L17) | Signal a data request and whether it is a store. |
| [18](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L18) | Supply the load/store address and the positioned store data. |
| [19](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L19) | Four write enables select individual bytes within the word. |
| [20](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L20) | Return request acceptance, response availability and a fault flag. |
| [21](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L21) | Read data is a whole word. MemoryAccess selects and extends the requested part. |
| [22](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L22) | The core can accept a data response, including a write acknowledgment. |
| [24](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L24) | RAM request valid and write control lead to BootLoader. |
| [25](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L25) | Local SDRAM offset and write data. |
| [26](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L26) | Byte lanes to modify. |
| [27](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L27) | RAM acceptance, completion and error come back separately. |
| [28](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L28) | Read word returned by the controller. |
| [29](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L29) | Acknowledge the RAM response to let the controller release it. |
| [31–32](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L31-L32) | The equivalent peripheral request and its offset and data. |
| [33](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L33) | Lane mask for the peripheral. |
| [34](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L34) | Ready, valid and error return from the UART/GPIO selection logic in CPU_top. |
| [35](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L35) | The selected peripheral returns a word. |
| [36–37](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L36-L37) | Acknowledge that word or write response. End of interface. |
| [39–40](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L39-L40) | A 33-bit exclusive RAM end preserves a carry out of bit 31. An end exactly at 4 GiB is legal. |
| [41](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L41) | Calculate the same bound for I/O. |
| [42](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L42) | These constant configuration checks run at initialization. |
| [43–45](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L43-L45) | Reject empty windows and bases or sizes with either low bit set. The vertical bar reduces the concatenated bits to one yes/no answer. |
| [46](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L46) | Reject an end above the address space. |
| [47–49](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L47-L49) | If each end extends past the other start, the two windows overlap. Adjacent windows may share an exclusive boundary. |
| [51](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L51) | Enumerate no pending reply, RAM reply, peripheral reply or a locally generated fault. |
| [52](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L52) | Save which target owes the current reply. |
| [53](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L53) | owner_data remembers the requester. prefer_data breaks ties. stalled holds the choice across backpressure. |
| [55–57](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L55-L57) | During a stall reuse the saved requester. The requester must keep its own payload stable. |
| [58](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L58) | With no stall, data wins when it is valid and fetch is absent or it is data's turn. Otherwise fetch wins. |
| [59](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L59) | Multiplex the corresponding address. |
| [60](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L60) | Only allow a request while idle, outside reset and with at least one valid initiator. |
| [61](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L61) | Subtract the RAM base. For RAM at 0x80000000, address 0x80000004 becomes offset 4. |
| [62](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L62) | Subtract the I/O base independently. For GPIO input, 0x10001004 becomes 0x1004. |
| [63](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L63) | Unsigned comparison with the size checks the RAM range. An address below the base wraps to a large offset. |
| [64–65](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L64-L65) | Only data operations can hit I/O. Fetching from UART DATA must not consume a received character. |
| [66](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L66) | Select the target's readiness. A miss can be accepted immediately because no device is needed. |
| [68](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L68) | Acknowledge the instruction request only if selected and accepted. |
| [69](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L69) | Do the same for data. Both cannot handshake on the same edge. |
| [70](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L70) | RAM sees valid only for an active RAM hit. |
| [71](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L71) | Fetches cannot write even if the other port is presenting a store. |
| [72](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L72) | Store payload is wired directly. It matters only on a valid write. |
| [73](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L73) | Present the CPU mask for a store and zero strobes for a read. |
| [74](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L74) | Only a selected I/O operation presents a valid peripheral request. |
| [75–76](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L75-L76) | Forward the data port's write flag and payload. They are ignored unless I/O valid is high. |
| [77](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L77) | Zero the I/O strobes on reads. |
| [79–82](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L79-L82) | Use the saved route to select RAM valid, I/O valid or a synthetic MISS response. IDLE yields false. Reset suppresses responses. |
| [83](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L83) | Use the saved owner to decide whose ready signal counts. |
| [84](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L84) | Only the outstanding RAM target receives that acknowledgment. |
| [85](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L85) | Likewise for I/O. |
| [86](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L86) | Only a saved fetch receives instruction response valid. |
| [87](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L87) | Only a saved data operation receives data response valid. |
| [88](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L88) | A successful instruction fetch always comes from RAM. |
| [89](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L89) | A data load can return either a peripheral word or RAM data. |
| [90](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L90) | A decode miss or RAM error raises instruction error. Only sample it with valid. |
| [91](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L91) | A peripheral transaction uses its own error. The remaining cases share RAM and decode errors. |
| [93–95](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L93-L95) | On a reset edge forget any outstanding target. |
| [96–98](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L96-L98) | Release the stall and initialize ownership and priority to instruction fetch. |
| [99–100](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L99-L100) | Remember the selected owner even when the device cannot accept yet. |
| [101](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L101) | Lock that selection if ready was low. |
| [102–103](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L102-L103) | Only after actual acceptance give the next tie to the opposite port. |
| [104–105](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L104-L105) | Record the target or MISS. This blocks further requests while waiting for completion. |
| [106–109](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L106-L109) | Return to IDLE only when a response is both offered and consumed. Until then hold the owner and route. |
| [111](../MD32_CPU/src/CPU/Memory/SystemBus.sv#L111) | End of the interconnect. |

### Trace a GPIO read

The diagnostic reads `gpio[1]` with a word load at physical address `0x10001004`. Data wins because the core is waiting on this load. Subtracting `0x10000000` yields `0x1004`, less than the integrated window size `0x100C`. The bus saves route IO and owner data. CPU_top selects GPIO and subtracts another `0x1000`. [Gpio](../MD32_CPU/src/CPU/Peripherals/Gpio.sv) sees offset 4 and returns the synchronized input. The data response goes back to the integer register file. An instruction fetch at that same address instead generates MISS.

An access in the gap between UART and GPIO can pass the bus window check but still fail the UART register decoder. The core receives an access fault either way.

## MachineTrap

[Open MachineTrap.v](../MD32_CPU/src/CPU/Control/MachineTrap.v)

| Lines | What the circuit does |
|---|---|
| [1](../MD32_CPU/src/CPU/Control/MachineTrap.v#L1) | Import opcode constants, including SYSTEM. |
| [2](../MD32_CPU/src/CPU/Control/MachineTrap.v#L2) | Import field constants such as register zero and instruction alignment. |
| [3](../MD32_CPU/src/CPU/Control/MachineTrap.v#L3) | Import CSR numbers, masks, causes and system instruction encodings. |
| [5–6](../MD32_CPU/src/CPU/Control/MachineTrap.v#L5-L6) | A hart is one hardware thread. This module handles its machine-mode exceptions and control/status registers (CSRs). |
| [7](../MD32_CPU/src/CPU/Control/MachineTrap.v#L7) | execute commits a system instruction. retire comes from normal writeback. Both are one-cycle indications. |
| [8](../MD32_CPU/src/CPU/Control/MachineTrap.v#L8) | Supply the instruction bits, current PC and integer source-register value. |
| [9](../MD32_CPU/src/CPU/Control/MachineTrap.v#L9) | Separate fetch failure, decoder rejection and misaligned control transfer. |
| [10](../MD32_CPU/src/CPU/Control/MachineTrap.v#L10) | Supply the bad branch or jump destination for mtval. |
| [11](../MD32_CPU/src/CPU/Control/MachineTrap.v#L11) | Distinguish misalignment from a failed memory transaction and load from store. |
| [12](../MD32_CPU/src/CPU/Control/MachineTrap.v#L12) | The original effective address is needed even when a request never reached the bus. |
| [13](../MD32_CPU/src/CPU/Control/MachineTrap.v#L13) | valid recognizes a system operation. writeback requests an integer register write. redirect selects a replacement PC. retired reports completion. |
| [14](../MD32_CPU/src/CPU/Control/MachineTrap.v#L14) | Return the replacement PC. |
| [15–16](../MD32_CPU/src/CPU/Control/MachineTrap.v#L15-L16) | Return the original CSR value for a read or read-modify-write instruction. |
| [18](../MD32_CPU/src/CPU/Control/MachineTrap.v#L18) | Store trap vector, scratch word, saved PC, reason and additional diagnostic value. |
| [19](../MD32_CPU/src/CPU/Control/MachineTrap.v#L19) | Keep 64-bit cycle and retired instruction counters even on this 32-bit CPU. |
| [20](../MD32_CPU/src/CPU/Control/MachineTrap.v#L20) | Separate freeze bits control the counters. |
| [21](../MD32_CPU/src/CPU/Control/MachineTrap.v#L21) | Keep the current and saved machine interrupt-enable bits. |
| [22–24](../MD32_CPU/src/CPU/Control/MachineTrap.v#L22-L24) | Split each 64-bit counter into named halves for 32-bit CSR accesses. |
| [26](../MD32_CPU/src/CPU/Control/MachineTrap.v#L26) | Compare the entire instruction to ECALL, a synchronous call into the trap handler. |
| [27](../MD32_CPU/src/CPU/Control/MachineTrap.v#L27) | Recognize EBREAK, a breakpoint exception. |
| [28](../MD32_CPU/src/CPU/Control/MachineTrap.v#L28) | Recognize MRET, the machine trap return. |
| [29](../MD32_CPU/src/CPU/Control/MachineTrap.v#L29) | Recognize WFI, which the core currently completes without sleeping. |
| [31–33](../MD32_CPU/src/CPU/Control/MachineTrap.v#L31-L33) | The 12-bit CSR address occupies instruction bits 31–20. |
| [34](../MD32_CPU/src/CPU/Control/MachineTrap.v#L34) | Five-bit source and destination fields identify x0–x31. The source field can also be an unsigned immediate. |
| [35–36](../MD32_CPU/src/CPU/Control/MachineTrap.v#L35-L36) | Declare the three-bit function and seven-bit opcode. |
| [37](../MD32_CPU/src/CPU/Control/MachineTrap.v#L37) | Split the 32-bit word from high to low into widths 12, 5, 3, 5, 7. No clock or extra storage is involved. |
| [39–41](../MD32_CPU/src/CPU/Control/MachineTrap.v#L39-L41) | Take funct3 bit 2 as the immediate selector and bits 1–0 as the operation. |
| [42](../MD32_CPU/src/CPU/Control/MachineTrap.v#L42) | Zero-extend the five-bit immediate or select the actual rs1 register contents. |
| [43](../MD32_CPU/src/CPU/Control/MachineTrap.v#L43) | The read decoder below identifies supported addresses. |
| [44](../MD32_CPU/src/CPU/Control/MachineTrap.v#L44) | Hold the combinational candidate for the new CSR value. |
| [46–47](../MD32_CPU/src/CPU/Control/MachineTrap.v#L46-L47) | Replace always requests a write. Set/clear suppress writing when the encoded source is zero. A nonzero register number containing zero still requests a write. |
| [48](../MD32_CPU/src/CPU/Control/MachineTrap.v#L48) | CSR address bits 11–10 equal to binary 11 mark read-only CSRs. |
| [49–50](../MD32_CPU/src/CPU/Control/MachineTrap.v#L49-L50) | Require SYSTEM, a real CSR operation, a supported address and a permitted write. Failure allows the illegal-instruction path to handle it. |
| [52–53](../MD32_CPU/src/CPU/Control/MachineTrap.v#L52-L53) | Tell the core whether it recognizes this system instruction. Recognizing ECALL is separate from taking the exception. |
| [54](../MD32_CPU/src/CPU/Control/MachineTrap.v#L54) | On execution, write the old CSR value to rd unless rd is x0. Suppressing that write does not suppress a CSR update. |
| [55](../MD32_CPU/src/CPU/Control/MachineTrap.v#L55) | MRET only redirects during its execution cycle. |
| [56–58](../MD32_CPU/src/CPU/Control/MachineTrap.v#L56-L58) | Declare a combinational trap decision, reason and diagnostic word. |
| [59](../MD32_CPU/src/CPU/Control/MachineTrap.v#L59) | Select a PC redirect for either entry or return. |
| [60](../MD32_CPU/src/CPU/Control/MachineTrap.v#L60) | A trap takes priority and jumps to mtvec. Otherwise a requested return uses mepc. |
| [62–64](../MD32_CPU/src/CPU/Control/MachineTrap.v#L62-L64) | Recompute the exception priority chain whenever an input changes. Earlier branches win. |
| [65–66](../MD32_CPU/src/CPU/Control/MachineTrap.v#L65-L66) | Assume a trap with mtval zero. The final else clears the trap when no condition matches. |
| [67–69](../MD32_CPU/src/CPU/Control/MachineTrap.v#L67-L69) | Fetch fault, cause 1. Save the faulting PC because instruction bits may be stale. |
| [70–72](../MD32_CPU/src/CPU/Control/MachineTrap.v#L70-L72) | Illegal instruction, cause 2. Require decode failure and no recognized system operation. Preserve the instruction bits. |
| [73–75](../MD32_CPU/src/CPU/Control/MachineTrap.v#L73-L75) | Misaligned instruction target, cause 0. Save the target in mtval while mepc will identify the branch or jump. |
| [76–78](../MD32_CPU/src/CPU/Control/MachineTrap.v#L76-L78) | Misaligned store or load, cause 6 or 4. Save the effective address. |
| [79–81](../MD32_CPU/src/CPU/Control/MachineTrap.v#L79-L81) | Store or load access fault, cause 7 or 5. This includes a failed SystemBus response. |
| [82–83](../MD32_CPU/src/CPU/Control/MachineTrap.v#L82-L83) | Executing ECALL raises cause 11. The default diagnostic value stays zero. |
| [84–86](../MD32_CPU/src/CPU/Control/MachineTrap.v#L84-L86) | Executing EBREAK raises cause 3. Record the breakpoint PC. |
| [87–91](../MD32_CPU/src/CPU/Control/MachineTrap.v#L87-L91) | Nothing matched. Cancel the default trap and drive a known cause value. |
| [93–96](../MD32_CPU/src/CPU/Control/MachineTrap.v#L93-L96) | Start combinational CSR readback with a known zero value and assume the CSR exists until decoded otherwise. |
| [97–99](../MD32_CPU/src/CPU/Control/MachineTrap.v#L97-L99) | MSTATUS reports machine mode as the fixed previous privilege level. |
| [100](../MD32_CPU/src/CPU/Control/MachineTrap.v#L100) | Return the current MIE bit. |
| [101–102](../MD32_CPU/src/CPU/Control/MachineTrap.v#L101-L102) | Return the saved MPIE bit. Other unassigned status bits remain zero. |
| [103–106](../MD32_CPU/src/CPU/Control/MachineTrap.v#L103-L106) | MCOUNTINHIBIT exposes the cycle and retirement freeze bits in their specified positions. |
| [107](../MD32_CPU/src/CPU/Control/MachineTrap.v#L107) | MISA identifies a 32-bit CPU with the I and M extensions. |
| [108](../MD32_CPU/src/CPU/Control/MachineTrap.v#L108) | MTVEC supplies the direct trap handler address. |
| [109](../MD32_CPU/src/CPU/Control/MachineTrap.v#L109) | MSCRATCH provides a software-owned temporary register. |
| [110](../MD32_CPU/src/CPU/Control/MachineTrap.v#L110) | MEPC identifies the saved instruction or software-selected return address. |
| [111](../MD32_CPU/src/CPU/Control/MachineTrap.v#L111) | MCAUSE tells the handler why execution stopped. |
| [112](../MD32_CPU/src/CPU/Control/MachineTrap.v#L112) | MTVAL gives the relevant instruction bits or address. |
| [113–114](../MD32_CPU/src/CPU/Control/MachineTrap.v#L113-L114) | MCYCLE and MCYCLEH read low and high halves of the clock count. |
| [115–116](../MD32_CPU/src/CPU/Control/MachineTrap.v#L115-L116) | MINSTRET and MINSTRETH read low and high halves of the retirement count. |
| [117–118](../MD32_CPU/src/CPU/Control/MachineTrap.v#L117-L118) | These recognized addresses keep the default zero. In particular, mie and mip have no active interrupt sources here. |
| [119–123](../MD32_CPU/src/CPU/Control/MachineTrap.v#L119-L123) | Also recognize the ranges for unused hardware performance counters, their upper halves and event selectors. Other unknown addresses set csr_implemented false. |
| [124–125](../MD32_CPU/src/CPU/Control/MachineTrap.v#L124-L125) | End of the read decoder. |
| [127](../MD32_CPU/src/CPU/Control/MachineTrap.v#L127) | Compute a possible new value from the operation independently of whether the clocked logic will accept it. |
| [128](../MD32_CPU/src/CPU/Control/MachineTrap.v#L128) | Replace copies the operand. |
| [129](../MD32_CPU/src/CPU/Control/MachineTrap.v#L129) | Set uses OR to make each selected bit one. |
| [130](../MD32_CPU/src/CPU/Control/MachineTrap.v#L130) | Clear uses AND with the inverted operand to make each selected bit zero. |
| [131–133](../MD32_CPU/src/CPU/Control/MachineTrap.v#L131-L133) | A non-operation leaves the old value unchanged and completes the combinational block. |
| [135–136](../MD32_CPU/src/CPU/Control/MachineTrap.v#L135-L136) | Begin the rising-edge register updates. Reset has highest priority. |
| [137](../MD32_CPU/src/CPU/Control/MachineTrap.v#L137) | Clear the trap vector. Until software sets it, trap entry goes to address zero. |
| [138](../MD32_CPU/src/CPU/Control/MachineTrap.v#L138) | Clear the handler scratch word. |
| [139](../MD32_CPU/src/CPU/Control/MachineTrap.v#L139) | Clear the saved return PC. |
| [140–141](../MD32_CPU/src/CPU/Control/MachineTrap.v#L140-L141) | Clear both the reason and diagnostic word. |
| [142–143](../MD32_CPU/src/CPU/Control/MachineTrap.v#L142-L143) | Disable current and saved interrupt enables. |
| [144–145](../MD32_CPU/src/CPU/Control/MachineTrap.v#L144-L145) | Start both 64-bit counters at zero. |
| [146–148](../MD32_CPU/src/CPU/Control/MachineTrap.v#L146-L148) | Clear the inhibit flags, so both counters are enabled when reset ends. |
| [149–150](../MD32_CPU/src/CPU/Control/MachineTrap.v#L149-L150) | Count every enabled cycle, including stalls and boot time. |
| [151–152](../MD32_CPU/src/CPU/Control/MachineTrap.v#L151-L152) | Count one instruction only when retirement is enabled and retired is true. |
| [154–155](../MD32_CPU/src/CPU/Control/MachineTrap.v#L154-L155) | On trap entry save the current PC, not the next PC. |
| [156–157](../MD32_CPU/src/CPU/Control/MachineTrap.v#L156-L157) | Capture the selected cause and diagnostic word on the same edge. |
| [158–159](../MD32_CPU/src/CPU/Control/MachineTrap.v#L158-L159) | Save the prior interrupt enable in MPIE and clear MIE for the handler. |
| [160–162](../MD32_CPU/src/CPU/Control/MachineTrap.v#L160-L162) | On MRET restore MIE from MPIE and set MPIE to one. The PC mux above uses mepc. |
| [163–164](../MD32_CPU/src/CPU/Control/MachineTrap.v#L163-L164) | Only an executing legal CSR write reaches this case. Entry and return take priority. |
| [165–168](../MD32_CPU/src/CPU/Control/MachineTrap.v#L165-L168) | Update just the writable interrupt-enable fields of MSTATUS. |
| [169](../MD32_CPU/src/CPU/Control/MachineTrap.v#L169) | Align MTVEC by clearing the low two bits. Vectored mode is unavailable. |
| [170](../MD32_CPU/src/CPU/Control/MachineTrap.v#L170) | Align MEPC to a four-byte boundary as well. |
| [171](../MD32_CPU/src/CPU/Control/MachineTrap.v#L171) | Write MSCRATCH, often used by trap software to preserve a register. |
| [172–173](../MD32_CPU/src/CPU/Control/MachineTrap.v#L172-L173) | Let software replace MCAUSE and MTVAL. |
| [174–177](../MD32_CPU/src/CPU/Control/MachineTrap.v#L174-L177) | Update the two counter inhibits. The increment tests on this edge still use their old values. |
| [178–180](../MD32_CPU/src/CPU/Control/MachineTrap.v#L178-L180) | Replace the requested half of MCYCLE, keeping the old opposite half. This later assignment wins over that edge's automatic increment. |
| [181–182](../MD32_CPU/src/CPU/Control/MachineTrap.v#L181-L182) | Apply the same rule to MINSTRET. A write to the counter itself overrides its normal retirement increment. |
| [183–188](../MD32_CPU/src/CPU/Control/MachineTrap.v#L183-L188) | No matching writable field means no stored update. Close the address case, priority chain and clocked block. |
| [189–190](../MD32_CPU/src/CPU/Control/MachineTrap.v#L189-L190) | Raise retired for a normal writeback or a system operation that completed without trapping. Freezing the counter does not suppress this output or its LED activity. |
| [192](../MD32_CPU/src/CPU/Control/MachineTrap.v#L192) | End of the machine-mode unit. |

### Trace a misaligned load

Suppose a word load at PC `0x40` targets `0x101` and software has set `mtvec = 0x200`. [MemoryAccess](../MD32_CPU/src/CPU/Memory/MemoryAccess.v) detects the alignment problem. The core suppresses the bus request. Lines 76–78 select cause 4. At the trap edge, `mepc = 0x40`, `mcause = 4`, `mtval = 0x101` and the PC becomes `0x200`. The failed load does not retire. If the handler returns without changing the instruction or its operands, the same load traps again. A handler intentionally skipping that 32-bit instruction can write `0x44` to mepc first.

### Trace a CSR instruction

For `csrrs x5, mcycle, x0`, the encoded source is zero. Lines 46–50 allow a read without requesting a CSR write. Lines 54 and 113 send the old low 32 bits of mcycle to x5. The cycle counter can still increment normally. For `csrrw x0, mtvec, x6`, the replacement write happens even though x0 discards the old value. Line 169 clears the low two bits.

See [machine-mode constants](../MD32_CPU/src/Macros/ISA/MachineMode.vh) for the numerical CSR and exception definitions.
