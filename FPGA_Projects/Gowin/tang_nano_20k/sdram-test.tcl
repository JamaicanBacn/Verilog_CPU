# Run in build/sdram-test to keep this destructive image separate from MD32.
set_device -name GW2AR-18C GW2AR-LV18QN88C8/I7
set rtl [file normalize ../../../../../MD32_CPU/src]
set_option -top_module SdramTest
set_option -verilog_std sysv2017
set_option -include_path $rtl
set_option -max_fanout 64
set_option -output_base_name sdram_test
add_file -type verilog $rtl/CPU/Memory/SDRAM.sv
add_file -type verilog $rtl/CPU/Top/Memory_Controller_top.sv
add_file -type verilog $rtl/CPU/Peripherals/Uart.sv
add_file -type verilog ../../SdramTest.sv
add_file ../../pins.cst
add_file ../../timing.sdc
run all
