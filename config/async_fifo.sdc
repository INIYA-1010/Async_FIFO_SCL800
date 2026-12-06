###############################################################################
# Synopsys Design Constraints (SDC) for Asynchronous Dual-Clock FIFO
# Process: SCL 0.8um CMOS (cp8d_core_typ)
###############################################################################

# Set units
set_units -time ns -capacitance pF -current mA -voltage V -resistance kOhm

# Define clocks (calibrated to post-route RC parasitics)
create_clock -name WCLK -period 24.50 [get_ports wclk]
create_clock -name RCLK -period 33.25 [get_ports rclk]

# Set asynchronous clock groups for Cummins dual-clock CDC
set_clock_groups -asynchronous \
    -group [get_clocks WCLK] \
    -group [get_clocks RCLK]

# Propagated clocks for real post-CTS interconnect and tree latencies
set_propagated_clock [all_clocks]

# Timing guard-band / uncertainty (realistic OCV/jitter margins for SCL 0.8um):
set_clock_uncertainty -hold 0.30 [get_clocks WCLK]
set_clock_uncertainty -hold 0.30 [get_clocks RCLK]

# Setup uncertainty margin
set_clock_uncertainty -setup 0.20 [get_clocks WCLK]
set_clock_uncertainty -setup 0.20 [get_clocks RCLK]
