# =============================================================================
# Parasitic Extraction (SPEF) — SCL 0.8um CMOS
# Input  : 7_routing/async_fifo_rt.def
# Output : 8_signoff_timing_spef/async_fifo_rt.spef ← directly into existing folder
# =============================================================================

read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/core_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/corner_cp8d.lef

read_def $::env(DESIGN_DIR)/7_routing/$::env(DESIGN_NAME)_rt.def

define_process_corner -ext_model_index 0 \
    $::env(DESIGN_DIR)/config/scl800_cal.rcx.lib

extract_parasitics \
    -ext_model_file $::env(DESIGN_DIR)/config/scl800_cal.rcx.lib \
    -lef_res

# Write directly into 8_signoff_timing_spef/
write_spef $::env(DESIGN_DIR)/8_signoff_timing_spef/$::env(DESIGN_NAME)_rt.spef

puts "\[STAGE 7 DONE\]: SPEF → 8_signoff_timing_spef/$::env(DESIGN_NAME)_rt.spef"
