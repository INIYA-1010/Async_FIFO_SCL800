# =============================================================================
# PDN Script (Optimized Flow) — SCL 0.8um CMOS (cp8d_core_typ)
# =============================================================================

set opt_dir "/labroot/OpenLane/Asyn_FIFO"
set pdk_dir "$::env(PDK_ROOT)/$::env(PDK)"

read_liberty "/labroot/OpenLane/Asyn_FIFO/config/cp8d_core_typ.lib"
read_lef "$pdk_dir/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/core_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/pads_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/corner_cp8d.lef"

read_def "$opt_dir/4_floorplan/async_fifo.def"

add_global_connection -net VDD    -pin_pattern VDD    -power
add_global_connection -net GROUND -pin_pattern GROUND -ground
global_connect

set_voltage_domain -name CORE -power VDD -ground GROUND
define_pdn_grid -name "Core_1" -voltage_domain CORE -pins "metal2"
set_pdnsim_net_voltage -net VDD    -voltage 5.0
set_pdnsim_net_voltage -net GROUND -voltage 0.0

add_pdn_stripe -grid "Core_1" -layer metal1 -width 7.0 -followpins -extend_to_core_ring
add_pdn_ring -grid "Core_1" -layer {metal1 metal2} -widths "10 10" -spacings "3 3" -core_offsets "10 10"
add_pdn_connect -grid "Core_1" -layers {metal1 metal2}

pdngen
write_def "$opt_dir/4_floorplan/async_fifo_pdn.def"
puts "\[STAGE 3 DONE\]: PDN -> $opt_dir/4_floorplan/async_fifo_pdn.def"
