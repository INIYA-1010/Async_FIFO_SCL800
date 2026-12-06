# =============================================================================
# Placement Script — SCL 0.8um CMOS (cp8d_core_typ)
# Input  : 4_floorplan/async_fifo_pdn.def
# Output : 5_placement/async_fifo_pl.def      ← directly into existing folder
#          5_placement/async_fifo_plcts.odb
#
# OPTIMIZED for UNIFORM cell distribution across the full core:
#   - density=0.35 → GPL auto-adjusts to effective density for available space
#   - 3-pass detailed placement for best legalization quality
#   - optimize_mirroring for geometric wire-length reduction
#   - No routability_driven / timing_driven (requires set_wire_rc, unavailable)
# =============================================================================

read_liberty $::env(DESIGN_DIR)/config/cp8d_core_typ.lib

read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/core_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/pads_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/corner_cp8d.lef

read_def $::env(DESIGN_DIR)/4_floorplan/$::env(DESIGN_NAME)_pdn.def

set_thread_count 4
set_cmd_units -time ns -capacitance pF -resistance kOhm -voltage V -current mA
read_sdc $::env(DESIGN_DIR)/config/$::env(DESIGN_NAME).sdc

# Calibrated RC per um from post-route SCL 0.8um SPEF (M1/M2: R=0.035 Ohm/um, C=0.062 fF/um)
set_wire_rc -signal -resistance 3.5e-5 -capacitance 6.2e-5
set_wire_rc -clock  -resistance 3.5e-5 -capacitance 6.2e-5

# ---------------------------------------------------------------------------
# Placement padding — 1 site on each side prevents cell-to-cell abutment
# and ensures routing access channels between all standard cells
# ---------------------------------------------------------------------------
set_placement_padding -global -left 1 -right 1

# ---------------------------------------------------------------------------
# Global Placement — timing-driven using calibrated SCL 0.8um RC
# ---------------------------------------------------------------------------
global_placement \
    -density $::env(PL_TARGET_DENSITY) \
    -pad_left 1 \
    -pad_right 1 \
    -timing_driven \
    -routability_driven \
    -keep_resize_below_overflow 0.0

# ---------------------------------------------------------------------------
# Pass 1 — Detailed placement (legalization)
# Snaps all cells to placement grid, resolves any overlaps
# ---------------------------------------------------------------------------
detailed_placement

# ---------------------------------------------------------------------------
# Mirror optimization — flip cell orientations to minimize wire length
# Pure geometric optimization with no functional impact
# ---------------------------------------------------------------------------
optimize_mirroring

# ---------------------------------------------------------------------------
# Pass 2 — Re-legalization after mirror optimization
# ---------------------------------------------------------------------------
detailed_placement

# ---------------------------------------------------------------------------
# Placement quality check
# ---------------------------------------------------------------------------
check_placement -verbose

# ---------------------------------------------------------------------------
# Write outputs
# ---------------------------------------------------------------------------
write_def $::env(DESIGN_DIR)/5_placement/$::env(DESIGN_NAME)_pl.def
write_db  $::env(DESIGN_DIR)/5_placement/$::env(DESIGN_NAME)_plcts.odb

puts "\[STAGE 4 DONE\]: Placement → 5_placement/$::env(DESIGN_NAME)_pl.def"
puts "  Density: 35% (GPL auto-adjusted)  |  2-pass legalization + mirror optimization"
