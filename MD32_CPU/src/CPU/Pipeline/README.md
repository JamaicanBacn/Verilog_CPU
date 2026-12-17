# MD32 execution pipeline

[CPUCore](../Top/CPUCore.v) connects [Pipeline](Pipeline.v) to
[MachineTrap](../Privileged/MachineTrap.v) and the optional RVFI monitor.
Fetch overlaps older instructions. Retirement remains in program order.
[PipelineController](PipelineController.v) uses the register bubble bits
and pending operations to drive stage enables and flushes.

| Stage | What happens | Signals to watch |
| --- | --- | --- |
| [Fetch](Fetch/FetchStage.v) | Request the PC and capture a successful response in IF/ID. | `fetched`, `pc`, `instruction` |
| [Decode](Decode/DecodeStage.v) | Read registers, form the immediate and choose controls. System instructions take the separate system execution path. | `decode_a`, `decode_b`, `decode_rd` |
| [Execute](Execute/ExecuteStage.v) | Transfer basic ALU results immediately. Multiply and divide launch once and wait for completion. [BranchDecisionUnit](Execute/BranchDecisionUnit.v) computes the target alongside it. | `ex_op`, `alu_busy`, `branch_taken` |
| [Memory](Memory/MemoryStage.v) | Check alignment and select byte lanes. Loads and stores wait for a response. Other operations can complete immediately. | `mem_address`, `d_req_valid`, `memwb_enable` |
| [Writeback](Writeback/WritebackStage.v) | Select the ALU result, load data or CSR value and gate the register write. | `wb_rd`, `write_en`, `write_data` |

## Timing and hazards

All four [stage registers](Registers) sample controls on the rising edge.
Reset or flush clears the payload and sets the bubble bit, even during a
hold. Otherwise, enable captures the input and a disabled register holds
its payload and control bits.

Each stage accepts a replacement on the edge its current instruction
advances. Without a replacement the departing stage becomes a bubble.
[ForwardingUnit](ForwardingUnit.v) selects operands for both the ALU and
branch comparison. EX saves both operands on the start edge so they survive
a MEM stall or multicycle operation even after the forwarding source retires.
An immediate transfer clears the started flag for the next instruction.
System instructions and illegal encodings wait for older instructions to drain.

The shared bus accepts one outstanding transaction. Loads and stores reserve
it from the incoming instruction response through the data response.
For other instructions the next request can replace a response on the same
edge. The PC advances on request acceptance. `response_pc` tags the returning
word or fault while `pc` already addresses the next instruction.
Run `make ipc-test` at the repository root to check this path with Spike.

`instruction_response_available`
and `data_response_available` indicate responses, including faults. The
corresponding ready signal must also be high to consume a response.

## EX branch recovery

A taken branch or jump redirects when EX can transfer it to EX/MEM.
On that edge, IF/ID and ID/EX flush. Older instructions continue, and
JAL and JALR carry the link value to writeback. An unaligned target traps
instead. The saved writeback target is for RVFI only.

If a sequential request is stalled, `held_pc` keeps its address stable.
If the bus has accepted it, `discard_fetch` marks the response for removal.
A response on the redirect edge is consumed immediately. Neither the word
nor a wrong-path fault enters the new instruction stream. A fetch error
received earlier waits until older instructions have had a chance to redirect.

Run `make -C MD32_CPU/src RVFI` to exercise branch recovery with a stalled
request and responses arriving before, on and after the redirect edge.

Run `make -C MD32_CPU/src Integration` from the repository root to exercise
the complete datapath. For control logic, run
`make -C MD32_CPU/src HazardDetectionUnit ForwardingUnit`.
