CPU := MD32_CPU/src
PROGRAM ?= hello_world
MAX_CYCLES ?= 10000000
SIM := $(CPU)/obj_dir/md32

# ACT4 has its own pinned compiler and reference model in Debian's home.
.PHONY: architecture-setup architecture-test
architecture-setup:
	python3 verification/architecture/setup.py

# Debian packages are system-wide. Install the pinned tools as the WSL user.
.PHONY: formal-packages formal-setup formal-test
formal-packages:
	bash verification/formal/setup.sh --packages

formal-setup:
	bash verification/formal/setup.sh
	$(MAKE) formal-test

formal-test:
	"$(HOME)/.local/bin/sby" -t verification/formal/smoke.sby

architecture-test: simulator
	$(MAKE) -C $(CPU) MachineTrap
	python3 verification/architecture/run.py $(SIM) $(MAX_CYCLES)

.PHONY: spike-setup spike-test
spike-setup:
	bash verification/spike/setup.sh

spike-test: simulator
	bash verification/spike/check.sh "$(SIM)"

# Keep the native Spike dependency out of the normal FPGA and RTL builds.
DIFF := $(CPU)/obj_dir/differential
DIFF_BUILD := -C $(CPU) -f Makefile -f ../../verification/differential/Makefile
.PHONY: differential differential-test differential-architecture-test
differential:
	$(MAKE) $(DIFF_BUILD) obj_dir/differential
ifdef IMAGE
	$(DIFF) "$(IMAGE)" "$(MAX_CYCLES)"
endif

differential-test:
	$(MAKE) $(DIFF_BUILD) obj_dir/differential obj_dir/comparator-test
	$(CPU)/obj_dir/comparator-test
	python3 verification/differential/regression.py $(DIFF)

.PHONY: ipc-test
ipc-test:
	$(MAKE) $(DIFF_BUILD) obj_dir/differential
	python3 -B verification/differential/throughput.py $(DIFF)

differential-architecture-test:
	$(MAKE) $(DIFF_BUILD) obj_dir/differential
	python3 verification/architecture/run.py $(DIFF) $(MAX_CYCLES)

# Export values as data for Python to validate. No user-supplied seed or
# latency value is interpreted as shell syntax.
export SEED BLOCKS ACCEPT FETCH LOAD STORE MAX_CYCLES WAVE
MS3_RUNNER := $(if $(filter 1,$(WAVE)),obj_dir/ms3-trace/VCPUCore,obj_dir/differential)
.PHONY: random-test stress-test coverage replay-test test-all ms3-build
ms3-build:
	$(MAKE) $(DIFF_BUILD) $(MS3_RUNNER)

random-test stress-test coverage: ms3-build
	python3 -B verification/differential/stress.py $(CPU)/$(MS3_RUNNER) $@

replay-test:
	$(MAKE) $(DIFF_BUILD) obj_dir/differential
	python3 -B verification/differential/replay_test.py $(DIFF)

# Run suites sequentially because they share obj_dir and ACT's build tree.
test-all:
	$(MAKE) test
	$(MAKE) spike-test
	$(MAKE) differential-test
	$(MAKE) ipc-test
	$(MAKE) architecture-test
	$(MAKE) differential-architecture-test
	$(MAKE) replay-test
	$(MAKE) random-test
	$(MAKE) coverage
	$(MAKE) stress-test

.PHONY: run simulator software test
run: simulator
ifndef IMAGE
	$(MAKE) -s -C software PROGRAM=$(PROGRAM)
	@$(SIM) "software/build/$(PROGRAM).elf" "$(MAX_CYCLES)"
else
	@$(SIM) "$(IMAGE)" "$(MAX_CYCLES)"
endif

simulator:
	$(MAKE) -s -C $(CPU) simulator

software:
	$(MAKE) -C software PROGRAM=$(PROGRAM)

test:
	$(MAKE) -C $(CPU) lint test
	$(MAKE) software-test board-test

.PHONY: software-test
software-test: simulator
	python3 software/tests/regression.py $(SIM)


BOARD := FPGA_Projects/Gowin/tang_nano_20k
.PHONY: board-test fpga-image fpga
board-test:
	$(MAKE) -C $(CPU) BoardBoot

fpga-image:
	$(MAKE) -C software PROGRAM=$(PROGRAM)
	python3 $(BOARD)/image.py software/build/$(PROGRAM).bin $(BOARD)/build

fpga: fpga-image
	python3 $(BOARD)/build.py
