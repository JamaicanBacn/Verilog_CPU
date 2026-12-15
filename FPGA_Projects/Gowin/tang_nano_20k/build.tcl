# Run from the generated build directory so $readmemh sees boot.hex.
set_device -name GW2AR-18 GW2AR-LV18QN88C8/I7
set rtl [file normalize ../../../../MD32_CPU/src]
set_option -top_module BoardTop
set_option -verilog_std sysv2017
set_option -include_path $rtl
set_option -output_base_name md32
foreach source [lsort [glob $rtl/CPU/*/*.v $rtl/CPU/*/*.sv]] {
    add_file -type verilog $source
}
add_file -type verilog ../ImageRom.sv
add_file -type verilog ../BoardTop.sv
add_file ../pins.cst
add_file ../timing.sdc
run all
