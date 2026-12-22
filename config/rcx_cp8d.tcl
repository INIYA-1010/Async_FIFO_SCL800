# =============================================================================
# Parasitic Extraction (SPEF) Script (Optimized Flow) — SCL 0.8um CMOS
# =============================================================================

set opt_dir "/labroot/OpenLane/Asyn_FIFO"
set pdk_dir "$::env(PDK_ROOT)/$::env(PDK)"

read_lef "$pdk_dir/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/core_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/corner_cp8d.lef"

read_def "$opt_dir/7_routing/async_fifo_rt.def"

define_process_corner -ext_model_index 0 "/labroot/OpenLane/Asyn_FIFO/config/scl800_cal.rcx.lib"
extract_parasitics -ext_model_file "/labroot/OpenLane/Asyn_FIFO/config/scl800_cal.rcx.lib" -lef_res

write_spef "$opt_dir/8_signoff_timing_spef/async_fifo_rt.spef"
puts "\[STAGE 7 DONE\]: SPEF -> $opt_dir/8_signoff_timing_spef/async_fifo_rt.spef"
