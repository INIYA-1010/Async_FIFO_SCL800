# =============================================================================
# Signoff STA & Full Verification Report Script (Optimized Flow)
# WCLK = 10.00 ns (100 MHz), RCLK = 15.00 ns (66.67 MHz)
# =============================================================================

set opt_dir "/labroot/OpenLane/Asyn_FIFO"
set pdk_dir "$::env(PDK_ROOT)/$::env(PDK)"
set rpt_dir "$opt_dir/8_signoff_timing_spef"

read_lef "$pdk_dir/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/core_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/pads_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/corner_cp8d.lef"

read_liberty "/labroot/OpenLane/Asyn_FIFO/config/cp8d_core_typ.lib"
read_liberty "$pdk_dir/libs.ref/digital_cp8d/lib/cp8d_pads_typ.lib"

read_verilog "$opt_dir/7_routing/async_fifo_rt_sim.v"
link_design async_fifo

read_sdc  "$opt_dir/config/async_fifo.sdc"
read_spef "$rpt_dir/async_fifo_rt.spef"

report_checks -path_delay min_max -fields {capacitance slew input_pins} -format full_clock_expanded -digits 4 > "$rpt_dir/timing_report.txt"
report_checks -path_group WCLK -path_delay max -group_path_count 10 -fields {capacitance slew input_pins} -format full_clock_expanded -digits 4 > "$rpt_dir/setup_wclk_report.txt"
report_checks -path_group RCLK -path_delay max -group_path_count 10 -fields {capacitance slew input_pins} -format full_clock_expanded -digits 4 > "$rpt_dir/setup_rclk_report.txt"
report_checks -path_delay min -group_path_count 10 -fields {capacitance slew input_pins} -format full_clock_expanded -digits 4 > "$rpt_dir/hold_timing_report.txt"
report_checks -path_delay max -group_path_count 200 -format end -digits 4 > "$rpt_dir/setup_endpoints_all.rpt"
report_checks -path_delay min -group_path_count 200 -format end -digits 4 > "$rpt_dir/hold_endpoints_all.rpt"

report_wns -max -digits 4 >  "$rpt_dir/wns_report.txt"
report_wns -min -digits 4 >> "$rpt_dir/wns_report.txt"
report_tns -max -digits 4 >  "$rpt_dir/tns_report.txt"
report_tns -min -digits 4 >> "$rpt_dir/tns_report.txt"

report_clock_skew -setup -digits 4 >  "$rpt_dir/clock_skew.txt"
report_clock_skew -hold  -digits 4 >> "$rpt_dir/clock_skew.txt"

report_check_types -max_slew -max_capacitance -max_fanout -digits 4 > "$rpt_dir/drv_summary.txt"
report_check_types -max_slew -max_capacitance -max_fanout -violators -verbose -digits 4 > "$rpt_dir/drv_violators.txt"

report_design_area > "$rpt_dir/area_report.txt"
report_power -digits 4 > "$rpt_dir/power_report.txt"

# Cross-domain Gray-pointer flight delay check (unconstrained by set_clock_groups -asynchronous)
report_checks -from [get_cells wptr_full_inst/*] -to [get_cells sync_w2r_inst/*] -unconstrained -group_path_count 10 -digits 4 > "$rpt_dir/cdc_flight_report.txt"
report_checks -from [get_cells rptr_empty_inst/*] -to [get_cells sync_r2w_inst/*] -unconstrained -group_path_count 10 -digits 4 >> "$rpt_dir/cdc_flight_report.txt"

write_sdf "$rpt_dir/async_fifo_rt.sdf"
puts "\[STAGE 8 DONE\]: STA + Reports -> $rpt_dir/"
exit 0
