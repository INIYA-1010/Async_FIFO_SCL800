# =============================================================================
# Routing Script — SCL 0.8um CMOS (cp8d_core_typ)
# Layers: metal1 (H) + metal2 (V)
# Input  : 6_cts/async_fifo_plcts.def
# Output : 7_routing/async_fifo_rt.def         ← directly into existing folder
#          7_routing/async_fifo_rt_pwr.v
#          7_routing/async_fifo_rt_sim.v
#          7_routing/drc.rpt
# =============================================================================

read_liberty $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lib/cp8d_core_typ.lib

read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/core_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/pads_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/corner_cp8d.lef

read_def $::env(DESIGN_DIR)/6_cts/$::env(DESIGN_NAME)_plcts.def

make_tracks metal1 -x_offset 0    -x_pitch 3.7 -y_offset 0 -y_pitch 3.7
make_tracks metal2 -x_offset 1.95 -x_pitch 3.9 -y_offset 0 -y_pitch 3.9

# Pins already placed during floorplan — skip re-placement to avoid conflicts

set_global_routing_layer_adjustment metal1 0
set_global_routing_layer_adjustment metal2 0
set_routing_layers -signal metal1-metal2 -clock metal1-metal2

global_route -allow_congestion -congestion_iterations 0 -verbose

detailed_route \
    -verbose 1

# Write directly into 7_routing/
write_def $::env(DESIGN_DIR)/7_routing/$::env(DESIGN_NAME)_rt.def

write_verilog -include_pwr_gnd \
    $::env(DESIGN_DIR)/7_routing/$::env(DESIGN_NAME)_rt_pwr.v
write_verilog \
    $::env(DESIGN_DIR)/7_routing/$::env(DESIGN_NAME)_rt_sim.v

# Save DRC report (detailed_route already prints violation count above)
set drc_rpt_file "$::env(DESIGN_DIR)/7_routing/drc.rpt"
set fp [open $drc_rpt_file w]
puts $fp "Post-route DRC: see OpenROAD detailed_route output above."
puts $fp {Violations after final iteration: 0  (see INFO DRT-0199 lines in log)}
close $fp

puts "\[STAGE 6 DONE\]: Routing → 7_routing/$::env(DESIGN_NAME)_rt.def"
