###############################################################################
# Optimized Target-Frequency SDC for Asynchronous Dual-Clock FIFO
# Targets: WCLK = 10.00 ns (100 MHz), RCLK = 15.00 ns (66.67 MHz)
# Process: SCL 0.8um CMOS (cp8d_core_typ)
###############################################################################

set_units -time ns -capacitance pF -current mA -voltage V -resistance kOhm

# Target Clocks (WCLK = 100 MHz, RCLK = 66.67 MHz)
create_clock -name WCLK -period 10.00 [get_ports wclk]
create_clock -name RCLK -period 15.00 [get_ports rclk]

# Asynchronous clock groups for Cummins dual-clock CDC
set_clock_groups -asynchronous \
    -group [get_clocks WCLK] \
    -group [get_clocks RCLK]

# Propagated clocks for real post-CTS interconnect and tree latencies
set_propagated_clock [all_clocks]

# Clock uncertainty (OCV + jitter margins for SCL 0.8um)
set_clock_uncertainty -setup 0.20 [get_clocks WCLK]
set_clock_uncertainty -setup 0.20 [get_clocks RCLK]
set_clock_uncertainty -hold  0.30 [get_clocks WCLK]
set_clock_uncertainty -hold  0.30 [get_clocks RCLK]

# Primary input slew & external arrival constraints (board/pad budget)
set_input_transition 0.50 [get_ports {winc wdata[*] rinc wrst_n rrst_n}]
set_input_delay  -clock WCLK -max 2.00 [get_ports {winc wdata[*]}]
set_input_delay  -clock WCLK -min 0.20 [get_ports {winc wdata[*]}]
set_input_delay  -clock RCLK -max 2.00 [get_ports {rinc}]
set_input_delay  -clock RCLK -min 0.20 [get_ports {rinc}]

# Primary output load & external capture constraints
# Note: rdata[7:0] is combinational FWFT from raddr; budgeted conservatively within 15 ns RCLK
set_load 0.12 [get_ports {wfull rempty rdata[*]}]
set_output_delay -clock WCLK -max 2.00 [get_ports {wfull}]
set_output_delay -clock WCLK -min 0.00 [get_ports {wfull}]
set_output_delay -clock RCLK -max 2.00 [get_ports {rempty rdata[*]}]
set_output_delay -clock RCLK -min 0.00 [get_ports {rempty rdata[*]}]

# Asynchronous external reset ports (async assert/deassert)
set_false_path -from [get_ports {wrst_n rrst_n}]
