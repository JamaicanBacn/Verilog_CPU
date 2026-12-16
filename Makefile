CPU := MD32_CPU/src
PROGRAM ?= hello_world
MAX_CYCLES ?= 10000000
SIM := $(CPU)/obj_dir/md32

# ACT4 has its own pinned compiler and reference model in Debian's home.
.PHONY: architecture-setup architecture-test
architecture-setup:
	python3 verification/architecture/setup.py

architecture-test: simulator
	$(MAKE) -C $(CPU) MachineTrap
	python3 verification/architecture/run.py $(SIM) $(MAX_CYCLES)

.PHONY: spike-setup spike-test
spike-setup:
	bash verification/spike/setup.sh

spike-test: simulator
	bash verification/spike/check.sh "$(SIM)"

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
