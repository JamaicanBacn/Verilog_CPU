# Loaded alongside MD32_CPU/src/Makefile to reuse the RVFI-enabled model.
DIFF := ../../verification/differential
SPIKE := $(HOME)/.local/share/md32/spike
SPIKE_PC := PKG_CONFIG_PATH="$(SPIKE)/lib/pkgconfig" pkg-config
DIFF_CPP := $(DIFF)/src/Runner.cpp $(DIFF)/src/Comparator.cpp $(DIFF)/src/SpikeReference.cpp

# Keep waveform instrumentation out of normal stress runs. Verilator builds
# this separate model only when replaying a single seed with WAVE=1.
obj_dir/ms3-trace/VCPU_Core: $(DIFF_CPP) $(wildcard $(DIFF)/include/*.h) $(DIFF)/Makefile \
                            Simulator/Image.h $(RTL) $(RTL_HEADERS) $(RVFI_SOURCE) Makefile
	@mkdir -p $(@D)
	+$(VERILATOR) $(LINT_FLAGS) $(TRACE_CPU_Core) --trace --cc --exe --build \
	    --top-module CPU_Core --Mdir $(@D) $(RTL) $(abspath $(DIFF_CPP)) \
	    -CFLAGS "-std=c++17 -I$(abspath Simulator) -I$(abspath $(DIFF)/include) -I$(SPIKE)/include" \
	    -LDFLAGS "-L$(SPIKE)/lib -Wl,-rpath,$(SPIKE)/lib -lriscv"

obj_dir/differential: $(DIFF_CPP) $(wildcard $(DIFF)/include/*.h) $(DIFF)/Makefile \
                      Simulator/Image.h $(MODEL_DIR)/CPU_Core/VCPU_Core__ALL.a $(RUNTIME_OBJECTS)
	@$(SPIKE_PC) --exists riscv-riscv || { echo "Run make spike-setup at the repository root"; exit 1; }
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -O2 -pthread -I$(DIFF)/include \
	    -ISimulator -I$(MODEL_DIR)/CPU_Core $(VERILATOR_INCLUDES) $(LDFLAGS) \
	    $(filter %.cpp %.a %.o,$^) $$($(SPIKE_PC) --cflags --libs riscv-riscv) $(LDLIBS) -o $@

obj_dir/comparator-test: $(DIFF)/src/ComparatorTest.cpp $(DIFF)/src/Comparator.cpp \
                         $(wildcard $(DIFF)/include/*.h) $(DIFF)/Makefile
	@mkdir -p obj_dir
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -I$(DIFF)/include $(filter %.cpp,$^) -o $@
