# MD32 execution pipeline

[CPUCore](../Top/CPUCore.v) connects [Pipeline](Pipeline.v) to
[MachineTrap](../Privileged/MachineTrap.v) and the optional RVFI monitor.
The five stages currently share **one instruction in flight**.
[PipelineController](PipelineController.v) uses the register bubble bits
and pending operations to drive stage enables and flushes.

| Stage | What happens | Signals to watch |
| --- | --- | --- |
| [Fetch](Fetch/FetchStage.v) | Request the PC and capture a successful response in IF/ID. | `fetched`, `pc`, `instruction` |
| [Decode](Decode/DecodeStage.v) | Read registers, form the immediate and choose controls. System instructions take the separate system execution path. | `decode_a`, `decode_b`, `decode_rd` |
| [Execute](Execute/ExecuteStage.v) | Start the ALU and wait for it to finish. [BranchDecisionUnit](Execute/BranchDecisionUnit.v) computes the target alongside it. | `ex_op`, `alu_busy`, `branch_taken` |
| [Memory](Memory/MemoryStage.v) | Check alignment and select byte lanes. Loads and stores wait for a response. Other operations can complete immediately. | `mem_address`, `d_req_valid`, `memwb_enable` |
| [Writeback](Writeback/WritebackStage.v) | Select the ALU result, load data or CSR value and gate the register write. | `wb_rd`, `write_en`, `write_data` |

## Timing and hazards

All four [stage registers](Registers) sample controls on the rising edge.
Reset or flush clears the payload and sets the bubble bit, even during a
hold. Otherwise, enable captures the input and a disabled register holds
its payload and control bits.

When an instruction advances, the receiving register captures it and the
source register clears. A load stays in EX/MEM while `data_pending` tracks
its accepted request. A successful response enables MEM/WB. System
instructions remain in IF/ID through their commit cycle. The next fetch
requires all four registers to be empty and no fetch response outstanding.

[HazardDetectionUnit](HazardDetectionUnit.v) qualifies branch and jump
redirects. The target is saved as EX drains and the decision is registered
for retirement. System redirects take priority and clear all stages.
[ForwardingUnit](ForwardingUnit.v) drives the execute operand selectors.
Forwarding and load-use stalls need overlapping instructions to occur in
the core, so their dedicated tests exercise these cases separately.

Run `make -C MD32_CPU/src Integration` from the repository root to exercise
the complete datapath. For control logic, run
`make -C MD32_CPU/src HazardDetectionUnit ForwardingUnit`.
