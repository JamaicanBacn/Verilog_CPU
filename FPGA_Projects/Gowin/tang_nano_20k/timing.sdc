create_clock -name sys_clk -period 37.037 [get_ports {sys_clk}]
# EM638325 rev 3.2 p.20, CL2. The forwarded clock samples commands
# halfway between system rising edges. Times are in nanoseconds.
create_generated_clock -name dram_clk -source [get_ports {sys_clk}] -divide_by 1 -invert [get_ports {O_sdram_clk}]
set_input_delay -clock dram_clk -max 6.5 [get_ports {IO_sdram_dq[*]}]
set_input_delay -clock dram_clk -min 2.0 [get_ports {IO_sdram_dq[*]}]
set_output_delay -clock dram_clk -max 1.5 [get_ports {O_sdram_cke O_sdram_cs_n O_sdram_ras_n O_sdram_cas_n O_sdram_wen_n O_sdram_addr[*] O_sdram_ba[*] O_sdram_dqm[*] IO_sdram_dq[*]}]
set_output_delay -clock dram_clk -min -1.0 [get_ports {O_sdram_cke O_sdram_cs_n O_sdram_ras_n O_sdram_cas_n O_sdram_wen_n O_sdram_addr[*] O_sdram_ba[*] O_sdram_dqm[*] IO_sdram_dq[*]}]
# Asynchronous inputs go only to first-stage synchronizers.
set_false_path -from [get_ports {reset_btn key_btn uart_rx}]
