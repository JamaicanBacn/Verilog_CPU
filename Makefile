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
	$(MAKE) software-test

.PHONY: software-test
software-test: simulator
	python3 software/tests/regression.py $(SIM)
