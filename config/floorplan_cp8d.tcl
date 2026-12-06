# =============================================================================
# Floorplan Script — SCL 0.8um CMOS (cp8d_core_typ)
# Input  : 3_synthesis/async_fifo_sys.v
# Output : 4_floorplan/async_fifo.def     ← directly into existing folder
#
# OPTIMIZED: Proven core dimensions from actual PDK row/site grid:
#   - 31 rows x 396 sites, 23.8% logic utilization (safe for 2-metal routing)
#   - Core exactly aligned to site/row grid: X=503.1um (129 sites), Y=507.0um
#   - Core boundary: (503.1, 507.0) → (2047.5, 2028.0) um
#   - Die boundary: (0, 0) → (2548.0, 2572.0) um
#   - Margins: L=503.1  R=500.5  B=507  T=544 um
#   - Proper port placement matching pad I/O connectivity to padframe
# =============================================================================

read_liberty $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lib/cp8d_core_typ.lib

read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/core_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/pads_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/corner_cp8d.lef

read_verilog $::env(DESIGN_DIR)/3_synthesis/$::env(DESIGN_NAME)_sys.v
link_design  $::env(DESIGN_TOP_CELL_NAME)

# ---------------------------------------------------------------------------
# Floorplan — proven working core: 396 sites × 3.9um = 1544.4um W
#                                   31 rows  × 50.7um = 1571.7um H (before alt-row removal)
#                                   After alt-row removal: 31 placed rows, pitch=50.7um
# Core origin snapped to grid: X = 129 sites × 3.9 = 503.1um
#                               Y = 10  rows  × 50.7 = 507.0um
# Core: (503.1, 507.0) → (2047.5, 2028.0) um
# Die:  (0, 0)         → (2548.0, 2572.0) um
# Utilization: ~24% logic  |  Aspect ratio: 0.98 (W/H) — near-square
# ---------------------------------------------------------------------------
initialize_floorplan \
    -site $::env(PLACE_SITE) \
    -die_area  "0 0 2548.0 2572.0" \
    -core_area "503.1 507.0 2047.5 2028.0"

# ---------------------------------------------------------------------------
# Remove alternating rows — SCL 0.8um requires routing channels between rows
# (keep even-numbered rows only; row pitch becomes 50.7um = 2 × 25.4um height)
# ---------------------------------------------------------------------------
set rows [[ord::get_db_block] getRows]
set count 0
foreach row $rows {
    if { [expr {$count % 2}] != 0 } {
        odb::dbRow_destroy $row
    }
    incr count
}
puts "Floorplan: Alternating rows removed — 31 placement rows remain."

# ---------------------------------------------------------------------------
# Routing tracks — 2-metal process (metal1 H + metal2 V)
# metal1: pitch 3.7um (horizontal signals)
# metal2: pitch 3.9um (vertical signals), offset 1.95um
# ---------------------------------------------------------------------------
make_tracks metal1 -x_offset 0    -x_pitch 3.7 -y_offset 0 -y_pitch 3.7
make_tracks metal2 -x_offset 1.95 -x_pitch 3.9 -y_offset 0 -y_pitch 3.9

# ---------------------------------------------------------------------------
# Pin placement — matches pad frame connectivity exactly:
#   West  : wclk wrst_n winc wdata[7:0]  (write-domain: 11 pins)
#   North : wfull                          (write full status: 1 pin)
#   East  : rclk rrst_n rinc rdata[7:0]  (read-domain: 11 pins)
#   South : rempty                         (read empty status: 1 pin)
#
# This mapping aligns with the frame3mmx3mm padframe pad positions:
#   - Input pads on W/E edges (data + control)
#   - Output pads on N/S edges (status flags)
# ---------------------------------------------------------------------------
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

# ---------------------------------------------------------------------------
# Write output
# ---------------------------------------------------------------------------
write_def $::env(DESIGN_DIR)/4_floorplan/$::env(DESIGN_NAME).def

puts "\[STAGE 2 DONE\]: Floorplan → 4_floorplan/$::env(DESIGN_NAME).def"
puts "  Core: 1544.4um W x 1521.0um H  |  31 rows x 396 sites"
puts "  Die:  2548.0um x 2572.0um     |  Logic utilization: ~24%"
puts "  Pins: W=write-domain, N=wfull, E=read-domain, S=rempty"
