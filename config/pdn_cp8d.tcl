# =============================================================================
# PDN Script — SCL 0.8um CMOS (cp8d_core_typ)
# Input  : 4_floorplan/async_fifo.def
# Output : 4_floorplan/async_fifo_pdn.def ← directly into existing folder
#
# OPTIMIZED for 2548x2572 die / 1544.4um x 1521um core:
#   - Follow-pin stripes: 7um metal1 (matches power rail in row standard cells)
#   - PDN ring: 10um metal1 + 10um metal2, 3um spacing, 10um core offset
#   - VDD=5.0V / GROUND=0V (SCL 0.8um process voltages)
# =============================================================================

read_liberty $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lib/cp8d_core_typ.lib

read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/core_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/pads_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/corner_cp8d.lef

read_def $::env(DESIGN_DIR)/4_floorplan/$::env(DESIGN_NAME).def

# ---------------------------------------------------------------------------
# Global power connections — SCL 0.8um uses VDD/GROUND (not VCC/VSS)
# ---------------------------------------------------------------------------
add_global_connection -net VDD    -pin_pattern VDD    -power
add_global_connection -net GROUND -pin_pattern GROUND -ground
global_connect

set_voltage_domain -name CORE -power VDD -ground GROUND

# ---------------------------------------------------------------------------
# PDN grid configuration
# ---------------------------------------------------------------------------
define_pdn_grid   -name "Core_1" -voltage_domain CORE -pins "metal2"

set_pdnsim_net_voltage -net VDD    -voltage 5.0
set_pdnsim_net_voltage -net GROUND -voltage 0.0

# Follow-pin stripes in metal1 (horizontal, one VDD+GND pair per cell row)
add_pdn_stripe \
    -grid "Core_1" \
    -layer metal1 \
    -width 7.0 \
    -followpins \
    -extend_to_core_ring

# Power ring: metal1 (H) + metal2 (V)
# 10um wide ring with 3um spacing, 10um offset from core boundary
add_pdn_ring -grid "Core_1" \
    -layer {metal1 metal2} \
    -widths  "10 10" \
    -spacings "3 3" \
    -core_offsets "10 10"

# Connect metal1 ↔ metal2 at ring corners via vias
add_pdn_connect -grid "Core_1" -layers {metal1 metal2}

pdngen

# ---------------------------------------------------------------------------
# Write output
# ---------------------------------------------------------------------------
write_def $::env(DESIGN_DIR)/4_floorplan/$::env(DESIGN_NAME)_pdn.def

puts "\[STAGE 3 DONE\]: PDN → 4_floorplan/$::env(DESIGN_NAME)_pdn.def"
