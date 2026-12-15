CPU := MD32_CPU/src
PROGRAM ?= hello_world
MAX_CYCLES ?= 10000000
SIM := $(CPU)/obj_dir/md32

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
