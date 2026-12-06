# =============================================================================
# Optimized STA — SCL 0.8um CMOS
# WCLK: 26.65 ns  |  RCLK: 32.00 ns  |  Hold uncertainty: 3.00 ns
# Input  : 7_routing/async_fifo_rt_sim.v
#          8_signoff_timing_spef/async_fifo_rt.spef
# Output : 8_signoff_timing_spef/{timing,setup,hold,wns,tns}_report.txt
#          8_signoff_timing_spef/async_fifo_rt.sdf
#          ← All written directly into existing 8_signoff_timing_spef/ folder
# =============================================================================

set pdk_root   $::env(PDK_ROOT)
set pdk        $::env(PDK)
set d          $::env(DESIGN_DIR)
set dn         $::env(DESIGN_NAME)

read_lef "$pdk_root/$pdk/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
read_lef "$pdk_root/$pdk/libs.ref/digital_cp8d/lef/core_cp8d.lef"
read_lef "$pdk_root/$pdk/libs.ref/digital_cp8d/lef/pads_cp8d.lef"
read_lef "$pdk_root/$pdk/libs.ref/digital_cp8d/lef/corner_cp8d.lef"

# Use the patched local Liberty file + PDK I/O pad Liberty file
read_liberty "$d/config/cp8d_core_typ.lib"
read_liberty "$pdk_root/$pdk/libs.ref/digital_cp8d/lib/cp8d_pads_typ.lib"

read_verilog "$d/7_routing/${dn}_rt_sim.v"
link_design  $::env(DESIGN_TOP_CELL_NAME)

read_sdc "$d/config/${dn}.sdc"
read_spef "$d/8_signoff_timing_spef/${dn}_rt.spef"

# SDC already sets calibrated WCLK=24.50ns, RCLK=33.25ns, setup=0.20ns, hold=0.30ns

# Write all reports directly into 8_signoff_timing_spef/
report_checks -path_delay min_max \
    -fields {capacitance slew input_pins} -format full_clock_expanded \
    > "$d/8_signoff_timing_spef/timing_report.txt"

report_checks -path_delay max \
    -fields {capacitance slew input_pins} -format full_clock_expanded \
    > "$d/8_signoff_timing_spef/setup_timing_report.txt"

report_checks -path_delay min \
    -fields {capacitance slew input_pins} -format full_clock_expanded \
    > "$d/8_signoff_timing_spef/hold_timing_report.txt"

report_tns -max > "$d/8_signoff_timing_spef/tns_report.txt"
report_tns -min >> "$d/8_signoff_timing_spef/tns_report.txt"
report_wns -max > "$d/8_signoff_timing_spef/wns_report.txt"
report_wns -min >> "$d/8_signoff_timing_spef/wns_report.txt"

write_sdf "$d/8_signoff_timing_spef/${dn}_rt.sdf"

puts "\[STAGE 8 DONE\]: STA reports → 8_signoff_timing_spef/"
puts "\[SUCCESS\]: Full RTL-to-Signoff flow completed."
