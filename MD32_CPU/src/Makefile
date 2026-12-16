VERILATOR ?= verilator
MODEL_DIR := obj_dir/models
REGRESSION := obj_dir/regression
VERILATOR_ROOT := $(shell $(VERILATOR) --getenv VERILATOR_ROOT)
RTL := $(sort $(wildcard CPU/*.v CPU/*.sv CPU/*/*.v CPU/*/*.sv))
RVFI_SOURCE := Verification/RVFI_Monitor.v
RTL_HEADERS := $(sort $(wildcard Macros/*.vh Macros/*/*.vh))
# The repository groups related modules in shared files and keeps some legacy ports.
LINT_FLAGS := -Wall -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-PINCONNECTEMPTY

MODELS := ProgramCounter BTB InstructionDecoder DecodeTop RegFile ImmGen \
          Basic_ALU ALU_top ALU_control Imm_gen MultiplicationUnit DivisionUnit \
          Branch_decision_Unit ForwardingUnit HarzardDetection_Control \
          IFID_reg IDEX_reg EXMEM_reg MEMWB_reg Memory_Controller SDRAM Gpio Uart SystemBus CPU_Core CPU_top CPU_rom_top
MODELS += RVFI_Monitor
# Only the standalone CPU model exposes trace pins. Board models keep their usual ports.
TRACE_CPU_Core := -DMD32_RVFI $(RVFI_SOURCE)
TRACE_RVFI_Monitor := $(RVFI_SOURCE)
MODEL_FLAGS_SystemBus := "-GRAM_BASE=32'h80000000"
MODEL_FLAGS_Uart := -GFREQ_HZ=921600
# Preserve the real bidirectional pads and expose the drive value and enable to C++.
MODEL_FLAGS_CPU_top := --pins-inout-enables
MODEL_FLAGS_CPU_rom_top := --pins-inout-enables
MODELS_LIBS := $(foreach m,$(MODELS),$(MODEL_DIR)/$(m)/V$(m)__ALL.a)
MODEL_INCLUDES := $(foreach m,$(MODELS),-I$(MODEL_DIR)/$(m))
TEST_SOURCES := $(filter-out TestBenches/src/BoardTest.cpp,$(sort $(wildcard TestBenches/src/*.cpp)))
TEST_OBJECTS := $(patsubst TestBenches/src/%.cpp,obj_dir/tests/src/%.o,$(TEST_SOURCES))
RUNTIME_OBJECTS := obj_dir/runtime/verilated.o obj_dir/runtime/verilated_threads.o
VERILATOR_INCLUDES := -isystem "$(VERILATOR_ROOT)/include" \
                      -isystem "$(VERILATOR_ROOT)/include/vltstd"
SUITES := ProgramCounter BTB InstructionDecoder DecodeTop RegFile ImmGen Basic_ALU \
          ALU_top MultiplicationUnit DivisionUnit Branch_decision_Unit ForwardingUnit \
          HarzardDetection_Control IFID_reg IDEX_reg EXMEM_reg MEMWB_reg \
          Memory_Controller Integration CPU_top CPU_rom_top MachineTrap Uart UartBoot SystemBus Gpio RVFI

.PHONY: all build test clean lint $(SUITES) $(addprefix lint-,$(MODELS))
all: test
build: $(REGRESSION)

test: $(REGRESSION)
	$(REGRESSION)

$(SUITES): $(REGRESSION)
	$(REGRESSION) $@

lint: $(addprefix lint-,$(MODELS))

define model_rules
$(MODEL_DIR)/$(1)/V$(1)__ALL.a: $(RTL) $(RTL_HEADERS) $(filter %.v,$(TRACE_$(1))) Makefile
	@mkdir -p $(MODEL_DIR)/$(1)
	$(VERILATOR) $(LINT_FLAGS) $(MODEL_FLAGS_$(1)) $(TRACE_$(1)) --cc --top-module $(1) --Mdir $(MODEL_DIR)/$(1) $(RTL)
	+$(MAKE) -s -C $(MODEL_DIR)/$(1) -f V$(1).mk V$(1)__ALL.a

lint-$(1):
	$(VERILATOR) --lint-only $(LINT_FLAGS) $(TRACE_$(1)) --top-module $(1) $(RTL)
endef
$(foreach m,$(MODELS),$(eval $(call model_rules,$(m))))

obj_dir/tests/src/%.o: TestBenches/src/%.cpp Makefile | $(MODELS_LIBS)
	@mkdir -p $(@D)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -pthread -MMD -MP -ITestBenches/include \
	    $(MODEL_INCLUDES) $(VERILATOR_INCLUDES) -c $< -o $@

obj_dir/runtime/%.o: $(VERILATOR_ROOT)/include/%.cpp Makefile
	@mkdir -p $(@D)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -pthread $(VERILATOR_INCLUDES) -c $< -o $@

$(REGRESSION): $(TEST_OBJECTS) $(MODELS_LIBS) $(RUNTIME_OBJECTS)
	$(CXX) $(LDFLAGS) -pthread $^ $(LDLIBS) -o $@

-include $(TEST_OBJECTS:.o=.d)

clean:
	$(RM) -r obj_dir

# A software run needs just the board model, not every unit-test model.
.PHONY: simulator
simulator: obj_dir/md32

obj_dir/md32: Simulator/Runner.cpp Simulator/Image.h TestBenches/include/CpuBoard.h TestBenches/include/TestSupport.h \
              $(MODEL_DIR)/CPU_top/VCPU_top__ALL.a $(RUNTIME_OBJECTS)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -pthread -ITestBenches/include \
	    -I$(MODEL_DIR)/CPU_top $(VERILATOR_INCLUDES) $(LDFLAGS) \
	    $(filter %.cpp %.a %.o,$^) $(LDLIBS) -o $@

BOARD := $(abspath ../../FPGA_Projects/Gowin/tang_nano_20k)
.PHONY: BoardBoot
BoardBoot:
	$(MAKE) -C ../../software PROGRAM=board
	python3 -B $(BOARD)/test_image.py
	python3 $(BOARD)/image.py ../../software/build/board.bin $(BOARD)/build/test
	mkdir -p obj_dir/BoardBoot
	$(VERILATOR) $(LINT_FLAGS) --pins-inout-enables --cc --exe --build \
	    --top-module BoardTop --Mdir obj_dir/BoardBoot -I$(BOARD)/build/test \
	    -CFLAGS "-I$(abspath TestBenches/include) -std=c++17" $(RTL) \
	    $(BOARD)/BoardTop.sv $(BOARD)/ImageRom.sv $(abspath TestBenches/src/BoardTest.cpp)
	cd $(BOARD)/build/test && $(abspath obj_dir/BoardBoot/VBoardTop)
