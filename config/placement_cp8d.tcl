# =============================================================================
# Timing-Driven Placement Script (Optimized Flow) — SCL 0.8um CMOS
# Uses WCLK = 10 ns, RCLK = 15 ns SDC constraints for critical-path clustering
# =============================================================================

set opt_dir "/labroot/OpenLane/Asyn_FIFO"
set pdk_dir "$::env(PDK_ROOT)/$::env(PDK)"

read_liberty "/labroot/OpenLane/Asyn_FIFO/config/cp8d_core_typ.lib"
read_lef "$pdk_dir/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/core_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/pads_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/corner_cp8d.lef"

read_def "$opt_dir/4_floorplan/async_fifo_pdn.def"

set_thread_count 4
set_cmd_units -time ns -capacitance pF -resistance kOhm -voltage V -current mA
read_sdc "$opt_dir/config/async_fifo.sdc"

set_wire_rc -signal -resistance 3.5e-5 -capacitance 6.2e-5
set_wire_rc -clock  -resistance 3.5e-5 -capacitance 6.2e-5

set_placement_padding -global -left 1 -right 1

# Compact timing-driven placement (~0.45 density) with 1-site left/right routing access padding
global_placement \
    -density 0.45 \
    -pad_left 1 \
    -pad_right 1 \
    -timing_driven \
    -routability_driven \
    -keep_resize_below_overflow 0.0

detailed_placement
optimize_mirroring
detailed_placement
check_placement -verbose

write_def "$opt_dir/5_placement/async_fifo_pl.def"
write_db  "$opt_dir/5_placement/async_fifo_plcts.odb"
puts "\[STAGE 4 DONE\]: Placement -> $opt_dir/5_placement/async_fifo_pl.def"
