# MD32 execution pipeline

[CPUCore](../Top/CPUCore.v) connects [Pipeline](Pipeline.v) to
[MachineTrap](../Privileged/MachineTrap.v) and the optional RVFI monitor.
The five stages currently share **one instruction in flight**.
[PipelineController](PipelineController.v) owns the state machine.

| Stage | What happens | Signals to watch |
| --- | --- | --- |
| [Fetch](Fetch/FetchStage.v) | Request the PC and capture a successful response in IF/ID. | `fetched`, `pc`, `instruction` |
| [Decode](Decode/DecodeStage.v) | Read registers, form the immediate and choose controls. System instructions take the separate system execution path. | `decode_a`, `decode_b`, `decode_rd` |
| [Execute](Execute/ExecuteStage.v) | Start the ALU and wait for it to finish. [BranchDecisionUnit](Execute/BranchDecisionUnit.v) computes the target alongside it. | `ex_op`, `alu_busy`, `branch_taken` |
| [Memory](Memory/MemoryStage.v) | Check alignment and select byte lanes. Loads and stores wait for a response. Other operations can complete immediately. | `mem_address`, `d_req_valid`, `complete` |
| [Writeback](Writeback/WritebackStage.v) | Select the ALU result, load data or CSR value and gate the register write. | `wb_rd`, `write_en`, `write_data` |

## Timing and hazards

The [stage registers](Registers) can hold copies of the same instruction.
For example, while a load waits for memory, IF/ID still holds that load.
The controller waits for a successful response before normal writeback.
The next fetch starts after retirement or a redirect.

[HazardDetectionUnit](HazardDetectionUnit.v) qualifies branch and jump
redirects. Fetch applies them at retirement, with system redirects taking
priority. The load-use stall and flush outputs remain disconnected.
[ForwardingUnit](ForwardingUnit.v) receives stage metadata, but the ALU
uses the register operands directly. The BTB is tested separately.

Run `make -C MD32_CPU/src Integration` from the repository root to exercise
the complete datapath. For control logic, run
`make -C MD32_CPU/src HazardDetectionUnit ForwardingUnit`.
