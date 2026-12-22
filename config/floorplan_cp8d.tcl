# =============================================================================
# Floorplan Script (Optimized Flow) — SCL 0.8um CMOS (cp8d_core_typ)
# Preserves exact padframe-compatible die/core geometry and alternating rows.
# =============================================================================

set opt_dir "/labroot/OpenLane/Asyn_FIFO"
set pdk_dir "$::env(PDK_ROOT)/$::env(PDK)"

read_liberty "/labroot/OpenLane/Asyn_FIFO/config/cp8d_core_typ.lib"
read_lef "$pdk_dir/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/core_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/pads_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/corner_cp8d.lef"

read_verilog "$opt_dir/3_synthesis/async_fifo_sys.v"
link_design async_fifo

initialize_floorplan \
    -site CORE \
    -die_area  "0 0 2548.0 2572.0" \
    -core_area "202.8 202.8 2347.8 2357.55"

# Remove alternating rows for 2-metal routing channels
set rows [[ord::get_db_block] getRows]
set count 0
foreach row $rows {
    if { [expr {$count % 2}] != 0 } {
        odb::dbRow_destroy $row
    }
    incr count
}
puts "Floorplan: Alternating rows removed — 31 placement rows remain."

make_tracks metal1 -x_offset 0    -x_pitch 3.7 -y_offset 0 -y_pitch 3.7
make_tracks metal2 -x_offset 1.95 -x_pitch 3.9 -y_offset 0 -y_pitch 3.9

set_io_pin_constraint \
    -pin_names {wclk wrst_n winc wdata[0] wdata[1] wdata[2] wdata[3] wdata[4] wdata[5] wdata[6] wdata[7]} \
    -region left:*
set_io_pin_constraint \
    -pin_names {wfull} \
    -region top:*
set_io_pin_constraint \
    -pin_names {rclk rrst_n rinc rdata[0] rdata[1] rdata[2] rdata[3] rdata[4] rdata[5] rdata[6] rdata[7]} \
    -region right:*
set_io_pin_constraint \
    -pin_names {rempty} \
    -region bottom:*

place_pins \
    -hor_layers {metal1} \
    -ver_layers {metal2} \
    -corner_avoidance 0 \
    -min_distance 3.9 \
    -group_pins { wdata[0] wdata[1] wdata[2] wdata[3] wdata[4] wdata[5] wdata[6] wdata[7] } \
    -group_pins { rdata[0] rdata[1] rdata[2] rdata[3] rdata[4] rdata[5] rdata[6] rdata[7] }

write_def "$opt_dir/4_floorplan/async_fifo.def"
puts "\[STAGE 2 DONE\]: Floorplan -> $opt_dir/4_floorplan/async_fifo.def"
