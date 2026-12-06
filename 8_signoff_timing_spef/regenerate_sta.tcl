# =============================================================================
# Post-Route Signoff STA Regeneration Script
# Uses: Optimized Netlist + Matching SPEF + SDC Constraints
# =============================================================================

set root_dir [expr {[info exists ::env(DESIGN_DIR)] ? $::env(DESIGN_DIR) : "/labroot/OpenLane/async_fifo_scl800"}]
set pdk_root [expr {[info exists ::env(PDK_ROOT)] ? $::env(PDK_ROOT) : "/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks"}]
set pdk      [expr {[info exists ::env(PDK)] ? $::env(PDK) : "scl_cp8d"}]

# 0. Load technology LEF first, followed by cell/pad/corner LEFs (required by OpenROAD)
read_lef "$pdk_root/$pdk/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
read_lef "$pdk_root/$pdk/libs.ref/digital_cp8d/lef/core_cp8d.lef"
read_lef "$pdk_root/$pdk/libs.ref/digital_cp8d/lef/pads_cp8d.lef"
read_lef "$pdk_root/$pdk/libs.ref/digital_cp8d/lef/corner_cp8d.lef"

# 1. Read SCL Liberty timing libraries
read_liberty "$root_dir/config/cp8d_core_typ.lib"
read_liberty "$pdk_root/$pdk/libs.ref/digital_cp8d/lib/cp8d_pads_typ.lib"

# 2. Read post-route gate netlist
read_verilog "$root_dir/7_routing/async_fifo_rt_sim.v"

# 3. Link top-level design
link_design async_fifo

# 4. Read Synopsys Design Constraints (SDC)
read_sdc "$root_dir/config/async_fifo.sdc"

# 5. Read back-annotated parasitic extraction (SPEF)
read_spef "$root_dir/8_signoff_timing_spef/async_fifo_rt.spef"

# 6. SDC (config/async_fifo.sdc) already sets calibrated WCLK=24.50ns, RCLK=33.25ns, setup=0.20ns, hold=0.30ns

# 7. Generate full-clock-expanded timing reports
report_checks -path_delay min_max -fields {capacitance slew input_pins} -format full_clock_expanded > "$root_dir/8_signoff_timing_spef/timing_report.txt"
report_checks -path_delay max -fields {capacitance slew input_pins} -format full_clock_expanded > "$root_dir/8_signoff_timing_spef/setup_timing_report.txt"
report_checks -path_delay min -fields {capacitance slew input_pins} -format full_clock_expanded > "$root_dir/8_signoff_timing_spef/hold_timing_report.txt"

# 8. Report WNS and TNS metrics (setup + hold)
report_wns -max > "$root_dir/8_signoff_timing_spef/wns_report.txt"
report_wns -min >> "$root_dir/8_signoff_timing_spef/wns_report.txt"
report_tns -max > "$root_dir/8_signoff_timing_spef/tns_report.txt"
report_tns -min >> "$root_dir/8_signoff_timing_spef/tns_report.txt"

# 9. Regenerate matching SDF back-annotation file
write_sdf "$root_dir/8_signoff_timing_spef/async_fifo_rt.sdf"

puts "=========================================================="
puts " \[SUCCESS\]: Post-route STA regeneration completed cleanly."
puts "=========================================================="
exit 0
