# =============================================================================
# Routing Script (Optimized Flow) — SCL 0.8um CMOS (metal1 + metal2)
# =============================================================================

set opt_dir "/labroot/OpenLane/Asyn_FIFO"
set pdk_dir "$::env(PDK_ROOT)/$::env(PDK)"

read_liberty "/labroot/OpenLane/Asyn_FIFO/config/cp8d_core_typ.lib"
read_lef "$pdk_dir/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/core_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/pads_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/corner_cp8d.lef"

read_def "$opt_dir/6_cts/async_fifo_plcts.def"

make_tracks metal1 -x_offset 0    -x_pitch 3.7 -y_offset 0 -y_pitch 3.7
make_tracks metal2 -x_offset 1.95 -x_pitch 3.9 -y_offset 0 -y_pitch 3.9

set_thread_count 4
set_global_routing_layer_adjustment metal1 0
set_global_routing_layer_adjustment metal2 0
set_routing_layers -signal metal1-metal2 -clock metal1-metal2

global_route -allow_congestion -congestion_iterations 0 -verbose
detailed_route -output_drc "$opt_dir/7_routing/drc_detailed.rpt" -verbose 1

write_def "$opt_dir/7_routing/async_fifo_rt.def"
write_verilog -include_pwr_gnd "$opt_dir/7_routing/async_fifo_rt_pwr.v"
write_verilog "$opt_dir/7_routing/async_fifo_rt_sim.v"

puts "\[STAGE 6 DONE\]: Routing -> $opt_dir/7_routing/async_fifo_rt.def"
