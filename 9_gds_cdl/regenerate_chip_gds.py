#!/usr/bin/env python3
"""
regenerate_chip_gds.py  —  KLayout batch script
Assembles the full-chip GDS: core layout + SCL 0.8um PadFrame (frame3mmx3mm).

The core GDS (2548 x 2572 um) is centered within the 3mm × 3mm padframe
so that the pad bond wires can reach the core I/O pins on all four edges.

Outputs:
  async_fifo_chip.gds — Full chip (core + padframe, 3mm × 3mm)

Run with:
  klayout -b -zz -r regenerate_chip_gds.py
"""
import pya
import os

# ─── Paths ────────────────────────────────────────────────────────────────────
PADFRAME_GDS   = '/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/PadFrame_cp8d/Padframe_database/pad_frame_gds/frame3mmx3mm.gds'
CORE_GDS       = '/labroot/OpenLane/async_fifo_scl800/9_gds_cdl/async_fifo.gds'
SILICON_ID_GDS = '/labroot/OpenLane/async_fifo_scl800/OS0064.gds'
OUTPUT_GDS     = '/labroot/OpenLane/async_fifo_scl800/9_gds_cdl/async_fifo_chip.gds'

# Bottom-left inner corner placement (horizontal orientation, 270 x 60 um)
# Sits inside the padring cavity (304.9..729.1, 304.9..721.0 um) with >45 um clearance
# to the inner VDD ring and >109 um clearance to core logic.
SILICON_ID_X_UM = 350.0
SILICON_ID_Y_UM = 350.0

DBU = 0.001  # 1 nm per database unit

print("=" * 60)
print("  Chip GDS Assembly — SCL 0.8um PadFrame + Core + OS0064")
print("=" * 60)

# ─── Validate inputs ──────────────────────────────────────────────────────────
for path, label in [(PADFRAME_GDS, "PadFrame GDS"), (CORE_GDS, "Core GDS"), (SILICON_ID_GDS, "Silicon ID GDS")]:
    if not os.path.isfile(path):
        raise FileNotFoundError(f"{label} not found: {path}")

# ─── Read both GDS files ──────────────────────────────────────────────────────
print(f"\n[1/4] Loading PadFrame: {PADFRAME_GDS}")
frame_layout = pya.Layout()
frame_layout.dbu = DBU
frame_layout.read(PADFRAME_GDS)
frame_top  = frame_layout.top_cell()
frame_bbox = frame_top.bbox()
frame_w_um = frame_bbox.width()  * DBU
frame_h_um = frame_bbox.height() * DBU
print(f"       Cell: '{frame_top.name}',  Size: {frame_w_um:.1f} x {frame_h_um:.1f} um")

print(f"\n[2/4] Loading Core: {CORE_GDS}")
core_layout = pya.Layout()
core_layout.dbu = DBU
core_layout.read(CORE_GDS)
core_top  = core_layout.top_cell()
core_bbox = core_top.bbox()
core_w_um = core_bbox.width()  * DBU
core_h_um = core_bbox.height() * DBU
print(f"       Cell: '{core_top.name}',  Size: {core_w_um:.1f} x {core_h_um:.1f} um")

# ─── Compute centering offset ─────────────────────────────────────────────────
# Center the core die inside the padframe
# Core die: 2548 x 2572 um (at origin in core_gds)
# PadFrame: 3000 x 3000 um (at origin in frame_gds)
# Offset to center: ((3000-2548)/2, (3000-2572)/2) = (226, 214) um
dx_um  = (frame_w_um - core_w_um) / 2.0
dy_um  = (frame_h_um - core_h_um) / 2.0
dx_dbu = int(round(dx_um / DBU))
dy_dbu = int(round(dy_um / DBU))

print(f"\n[3/4] Centering core within padframe:")
print(f"       PadFrame: {frame_w_um:.1f} x {frame_h_um:.1f} um")
print(f"       Core die: {core_w_um:.1f} x {core_h_um:.1f} um")
print(f"       Offset:   ({dx_um:.1f}, {dy_um:.1f}) um")
print(f"       Core logic (503.1–2047.5, 507–2028 um) maps to padframe coords:")
print(f"       X: {dx_um+503.1:.1f} – {dx_um+2047.5:.1f} um")
print(f"       Y: {dy_um+507.0:.1f} – {dy_um+2028.0:.1f} um")

# ─── Assemble chip layout ─────────────────────────────────────────────────────
print(f"\n[4/4] Assembling chip layout...")
chip_layout = pya.Layout()
chip_layout.dbu = DBU

# Start from padframe as the base
chip_layout.read(PADFRAME_GDS)

# Create top-level chip cell
top_cell = chip_layout.create_cell("async_fifo_chip")

# Reference the padframe at origin
frame_cell = chip_layout.cell("frame3mmx3mm")
if frame_cell is None:
    raise RuntimeError("frame3mmx3mm cell not found after reading padframe GDS")
top_cell.insert(pya.CellInstArray(
    frame_cell.cell_index(),
    pya.Trans(0, 0)
))

# Read core shapes and copy into chip_layout with centering offset
temp = pya.Layout()
temp.dbu = DBU
temp.read(CORE_GDS)
temp_top = temp.top_cell()

# Core boundary clip in core GDS coordinates (um): leaves core cells, rings,
# and all internal routing intact while trimming the 24 I/O outer die-margin
# stubs right outside the core PDN rings before connecting them cleanly to the
# 24 individual physical pads in frame3mmx3mm.
CORE_CLIP_XMIN_UM = 464.0
CORE_CLIP_YMIN_UM = 430.0
CORE_CLIP_XMAX_UM = 2086.5
CORE_CLIP_YMAX_UM = 2092.0
core_clip_box = pya.Box(
    int(round(CORE_CLIP_XMIN_UM / DBU)),
    int(round(CORE_CLIP_YMIN_UM / DBU)),
    int(round(CORE_CLIP_XMAX_UM / DBU)),
    int(round(CORE_CLIP_YMAX_UM / DBU)),
)
core_clip_region = pya.Region(core_clip_box)

core_cell = chip_layout.create_cell("async_fifo_core")
for layer_idx in temp.layer_indices():
    layer_info  = temp.get_info(layer_idx)
    target_layer = chip_layout.layer(layer_info)
    region = pya.Region(temp_top.begin_shapes_rec(layer_idx))
    if (layer_info.layer, layer_info.datatype) in ((8, 0), (9, 0), (10, 0)):
        region = region & core_clip_region
    core_cell.shapes(target_layer).insert(region)

# Preserve top-level power labels and add crisp labels at both core exits and
# physical pad ports on metal1.label (8/7) and metal2.label (10/7).
PIN_TEXT_SIZE_DBU = int(round(5.0 / DBU))
pin_label_count = 0
for layer_idx in temp.layer_indices():
    layer_info = temp.get_info(layer_idx)
    if (layer_info.layer, layer_info.datatype) not in ((8, 7), (10, 7)):
        continue
    target_layer = chip_layout.layer(layer_info)
    for sh in temp_top.shapes(layer_idx).each():
        if sh.is_text():
            txt = sh.text
            if txt.string in ("VDD", "GROUND"):
                cx = max(CORE_CLIP_XMIN_UM, min(CORE_CLIP_XMAX_UM, txt.x * DBU))
                cy = max(CORE_CLIP_YMIN_UM, min(CORE_CLIP_YMAX_UM, txt.y * DBU))
                core_txt = pya.Text(txt.string, pya.Trans(int(round(cx / DBU)), int(round(cy / DBU))))
                core_txt.size = PIN_TEXT_SIZE_DBU
                core_cell.shapes(target_layer).insert(core_txt)
                pin_label_count += 1

# Insert core with centering translation
top_cell.insert(pya.CellInstArray(
    core_cell.cell_index(),
    pya.Trans(pya.Point(dx_dbu, dy_dbu))
))

# ─── Cavity Signal Routing (24 Core Pins -> 24 Individual Pads) & Power Straps
m1_layer   = chip_layout.layer(8, 0)
via_layer  = chip_layout.layer(9, 0)
m2_layer   = chip_layout.layer(10, 0)
m1_lbl_lyr = chip_layout.layer(8, 7)
m2_lbl_lyr = chip_layout.layer(10, 7)

def _dbu(v_um):
    return int(round(v_um / DBU))

def add_box(layer, x0, y0, x1, y1):
    top_cell.shapes(layer).insert(pya.Box(_dbu(min(x0, x1)), _dbu(min(y0, y1)),
                                          _dbu(max(x0, x1)), _dbu(max(y0, y1))))

def add_via(x, y):
    # SCL CP8D DRC: 1.5x1.5 um via, >= 0.5 um M1/M2 enclosure -> 2.7x2.7 um pads
    add_box(via_layer, x - 0.75, y - 0.75, x + 0.75, y + 0.75)
    add_box(m1_layer,  x - 1.35, y - 1.35, x + 1.35, y + 1.35)
    add_box(m2_layer,  x - 1.35, y - 1.35, x + 1.35, y + 1.35)

def add_wire_seg(layer, x0, y0, x1, y1, width):
    hw = width / 2.0
    if abs(y1 - y0) < 1e-6:
        add_box(layer, min(x0, x1) - hw, y0 - hw, max(x0, x1) + hw, y0 + hw)
    elif abs(x1 - x0) < 1e-6:
        add_box(layer, x0 - hw, min(y0, y1) - hw, x0 + hw, max(y0, y1) + hw)
    else:
        raise ValueError(f"Non-Manhattan segment: ({x0},{y0}) -> ({x1},{y1})")

def route_segments(waypoints):
    """Route list of (x_um, y_um, layer_tag) where layer_tag is 'm1' or 'm2' for leg -> point."""
    # Each entry in waypoints is (x, y, out_layer), where out_layer is layer leaving this point
    # (None on final point). Insert via when incoming layer != outgoing layer.
    prev_layer = None
    for idx in range(len(waypoints) - 1):
        x0, y0, lyr = waypoints[idx]
        x1, y1, _   = waypoints[idx + 1]
        if prev_layer is not None and prev_layer != lyr:
            add_via(x0, y0)
        if lyr == "m1":
            add_wire_seg(m1_layer, x0, y0, x1, y1, 1.7)
        else:
            add_wire_seg(m2_layer, x0, y0, x1, y1, 2.4)
        prev_layer = lyr

# Core exit coordinates in chip coordinate frame (core + (226.0, 214.0))
CX_W = CORE_CLIP_XMIN_UM + dx_um   # 690.0 um (metal1)
CX_E = CORE_CLIP_XMAX_UM + dx_um   # 2311.0 um (metal1)
CY_S = CORE_CLIP_YMIN_UM + dy_um   # 644.0 um (metal2)
CY_N = CORE_CLIP_YMAX_UM + dy_um   # 2306.0 um (metal2)

# Non-crossing planar 1-to-1 routing for all 24 I/O pins (metal1 H / metal2 V,
# landing on metal2 at inner pad boundary x=304.9 / 2695.1 or y=304.9 / 2695.1)
PIN_ROUTES = [
    # West core edge (11 signals -> PAD3, PAD2, PAD1, PAD24..PAD17)
    ("wrst_n",   [(CX_W, 1350.5 + dy_um, "m1"), (670.0, 1350.5 + dy_um, "m2"),
                  (670.0, 580.0, "m1"), (1120.0, 580.0, "m2"), (1120.0, 303.4, None)],
                 (1120.0, 315.0)),   # PAD3 (South ASPAD00)
    ("winc",     [(CX_W, 1283.9 + dy_um, "m1"), (650.0, 1283.9 + dy_um, "m2"),
                  (650.0, 540.0, "m1"), (870.6, 540.0, "m2"), (870.6, 303.4, None)],
                 (870.6, 315.0)),    # PAD2 (South SPAD00)
    ("wdata[0]", [(CX_W, 1261.7 + dy_um, "m1"), (630.0, 1261.7 + dy_um, "m2"),
                  (630.0, 325.0, "m1"), (420.0, 325.0, "m2"), (420.0, 303.4, None)],
                 (420.0, 315.0)),    # PAD1 (South ASPAD00, clears OS0064 350..620 x 350..410)
    ("wdata[3]", [(CX_W, 1239.5 + dy_um, "m1"), (610.0, 1239.5 + dy_um, "m2"),
                  (610.0, 520.6, "m1"), (330.0, 520.6, "m2"), (303.4, 520.6, None)],
                 (315.0, 520.6)),    # PAD24 (West SPAD00)
    ("wdata[1]", [(CX_W, 1258.0 + dy_um, "m1"), (590.0, 1258.0 + dy_um, "m2"),
                  (590.0, 770.0, "m1"), (330.0, 770.0, "m2"), (303.4, 770.0, None)],
                 (315.0, 770.0)),    # PAD23 (West ASPAD00)
    ("wdata[6]", [(CX_W, 1454.1 + dy_um, "m1"), (570.0, 1454.1 + dy_um, "m2"),
                  (570.0, 1570.6, "m1"), (330.0, 1570.6, "m2"), (303.4, 1570.6, None)],
                 (315.0, 1570.6)),   # PAD22 (West SPAD00)
    ("wdata[7]", [(CX_W, 1372.7 + dy_um, "m1"), (550.0, 1372.7 + dy_um, "m2"),
                  (550.0, 2236.75, "m1"), (330.0, 2236.75, "m2"), (303.4, 2236.75, None)],
                 (315.0, 2236.75)),  # PAD21 (West ASPAD00)
    ("wdata[2]", [(CX_W, 1502.2 + dy_um, "m1"), (530.0, 1502.2 + dy_um, "m2"),
                  (530.0, 2486.15, "m1"), (330.0, 2486.15, "m2"), (303.4, 2486.15, None)],
                 (315.0, 2486.15)),  # PAD20 (West SPAD00)
    ("wclk",     [(CX_W, 1402.3 + dy_um, "m1"), (510.0, 1402.3 + dy_um, "m2"),
                  (510.0, 2540.0, "m1"), (420.0, 2540.0, "m2"), (420.0, 2696.6, None)],
                 (420.0, 2685.0)),   # PAD19 (North ASPAD00)
    ("wdata[5]", [(CX_W, 1505.9 + dy_um, "m1"), (490.0, 1505.9 + dy_um, "m2"),
                  (490.0, 2570.0, "m1"), (870.6, 2570.0, "m2"), (870.6, 2696.6, None)],
                 (870.6, 2685.0)),   # PAD18 (North SPAD00)
    ("wdata[4]", [(CX_W, 1232.1 + dy_um, "m1"), (470.0, 1232.1 + dy_um, "m2"),
                  (470.0, 2600.0, "m1"), (1120.0, 2600.0, "m2"), (1120.0, 2696.6, None)],
                 (1120.0, 2685.0)),  # PAD17 (North ASPAD00)

    # North core edge (1 signal -> PAD16)
    ("wfull",    [(1183.65 + dx_um, CY_N, "m2"), (1183.65 + dx_um, 2490.0, "m1"),
                  (1570.6, 2490.0, "m2"), (1570.6, 2696.6, None)],
                 (1570.6, 2685.0)),  # PAD16 (North SPAD00)

    # East core edge (11 signals -> PAD15..PAD5)
    ("rdata[5]", [(CX_E, 1653.9 + dy_um, "m1"), (2330.0, 1653.9 + dy_um, "m2"),
                  (2330.0, 2600.0, "m1"), (1820.0, 2600.0, "m2"), (1820.0, 2696.6, None)],
                 (1820.0, 2685.0)),  # PAD15 (North ASPAD00)
    ("rdata[6]", [(CX_E, 1428.2 + dy_um, "m1"), (2350.0, 1428.2 + dy_um, "m2"),
                  (2350.0, 2570.0, "m1"), (2270.6, 2570.0, "m2"), (2270.6, 2696.6, None)],
                 (2270.6, 2685.0)),  # PAD14 (North SPAD00)
    ("rdata[2]", [(CX_E, 2053.5 + dy_um, "m1"), (2370.0, 2053.5 + dy_um, "m2"),
                  (2370.0, 2540.0, "m1"), (2520.0, 2540.0, "m2"), (2520.0, 2696.6, None)],
                 (2520.0, 2685.0)),  # PAD13 (North ASPAD00)
    ("rdata[4]", [(CX_E, 1143.3 + dy_um, "m1"), (2390.0, 1143.3 + dy_um, "m2"),
                  (2390.0, 2486.15, "m1"), (2670.0, 2486.15, "m2"), (2696.6, 2486.15, None)],
                 (2685.0, 2486.15)), # PAD12 (East SPAD00)
    ("rdata[7]", [(CX_E, 1613.2 + dy_um, "m1"), (2410.0, 1613.2 + dy_um, "m2"),
                  (2410.0, 2236.75, "m1"), (2670.0, 2236.75, "m2"), (2696.6, 2236.75, None)],
                 (2685.0, 2236.75)), # PAD11 (East ASPAD00)
    ("rdata[3]", [(CX_E, 1158.1 + dy_um, "m1"), (2430.0, 1158.1 + dy_um, "m2"),
                  (2430.0, 1570.6, "m1"), (2670.0, 1570.6, "m2"), (2696.6, 1570.6, None)],
                 (2685.0, 1570.6)),  # PAD10 (East SPAD00)
    ("rdata[1]", [(CX_E, 1309.8 + dy_um, "m1"), (2450.0, 1309.8 + dy_um, "m2"),
                  (2450.0, 770.0, "m1"), (2670.0, 770.0, "m2"), (2696.6, 770.0, None)],
                 (2685.0, 770.0)),   # PAD9 (East ASPAD00)
    ("rclk",     [(CX_E, 973.1 + dy_um, "m1"), (2470.0, 973.1 + dy_um, "m2"),
                  (2470.0, 520.6, "m1"), (2670.0, 520.6, "m2"), (2696.6, 520.6, None)],
                 (2685.0, 520.6)),   # PAD8 (East SPAD00)
    ("rdata[0]", [(CX_E, 1195.1 + dy_um, "m1"), (2490.0, 1195.1 + dy_um, "m2"),
                  (2490.0, 450.0, "m1"), (2520.0, 450.0, "m2"), (2520.0, 303.4, None)],
                 (2520.0, 315.0)),   # PAD7 (South ASPAD00)
    ("rinc",     [(CX_E, 902.8 + dy_um, "m1"), (2510.0, 902.8 + dy_um, "m2"),
                  (2510.0, 490.0, "m1"), (2270.6, 490.0, "m2"), (2270.6, 303.4, None)],
                 (2270.6, 315.0)),   # PAD6 (South SPAD00)
    ("rrst_n",   [(CX_E, 895.4 + dy_um, "m1"), (2530.0, 895.4 + dy_um, "m2"),
                  (2530.0, 530.0, "m1"), (1820.0, 530.0, "m2"), (1820.0, 303.4, None)],
                 (1820.0, 315.0)),   # PAD5 (South ASPAD00)

    # South core edge (1 signal -> PAD4)
    ("rempty",   [(1905.15 + dx_um, CY_S, "m2"), (1905.15 + dx_um, 580.0, "m1"),
                  (1570.6, 580.0, "m2"), (1570.6, 303.4, None)],
                 (1570.6, 315.0)),   # PAD4 (South SPAD00)
]

for name, wps, pad_lbl_pt in PIN_ROUTES:
    route_segments(wps)
    # Place readable labels at both core exit and pad port
    x_core, y_core, _ = wps[0]
    for lbl_pt in ((x_core, y_core), pad_lbl_pt):
        t = pya.Text(name, pya.Trans(_dbu(lbl_pt[0]), _dbu(lbl_pt[1])))
        t.size = PIN_TEXT_SIZE_DBU
        top_cell.shapes(m2_lbl_lyr).insert(t)
        pin_label_count += 1

# Core Power Ring <-> Power Pads (PVDD01 / PVSS01) Straps
# Metal1 horizontally across cavity (under vertical metal2 signal tracks),
# dropping 2x2 M2_M1 via arrays onto the target core metal2 ring and pad metal2 bus.
def add_power_strap(y0, y1, ring_x0, ring_x1, pad_m1_end_x, pad_via_xs, pad_m2_x0, pad_m2_x1, net_name):
    ymid = (y0 + y1) / 2.0
    if ring_x0 < pad_via_xs[0]:  # East side
        add_box(m1_layer, ring_x0, y0, pad_m1_end_x, y1)
    else:                        # West side
        add_box(m1_layer, pad_m1_end_x, y0, ring_x1, y1)
    add_box(m2_layer, pad_m2_x0, y0, pad_m2_x1, y1)
    ring_xs = (ring_x0 + 3.0, ring_x1 - 3.0)
    via_ys  = (ymid - 2.0, ymid + 2.0)
    for vx in ring_xs + tuple(pad_via_xs):
        for vy in via_ys:
            add_box(via_layer, vx - 0.75, vy - 0.75, vx + 0.75, vy + 0.75)
    t = pya.Text(net_name, pya.Trans(_dbu((pad_m2_x0 + pad_m2_x1) / 2.0), _dbu(ymid)))
    t.size = PIN_TEXT_SIZE_DBU
    top_cell.shapes(m2_lbl_lyr).insert(t)

# West PVDD01 (pad m2: x<=304.55, y=1065.4..1161.0) <-> West core VDD m2 ring (696.1..706.1)
add_power_strap(1107.9, 1117.9, 696.1, 706.1, 329.0, (332.0, 336.0), 299.0, 339.0, "VDD")
# East PVDD01 (pad m2: x>=2695.45, y=1790.2..1885.8) <-> East core VDD m2 ring (2296.5..2306.5)
add_power_strap(1833.0, 1843.0, 2296.5, 2306.5, 2671.0, (2664.0, 2668.0), 2661.0, 2701.0, "VDD")
# West PVSS01 (pad m2: x<=304.90, y=1809.65..1870.95) <-> West core GROUND m2 ring (709.1..719.1)
add_power_strap(1846.0, 1856.0, 709.1, 719.1, 329.0, (332.0, 336.0), 299.0, 339.0, "GROUND")
# East PVSS01 (pad m2: x>=2695.10, y=1080.25..1141.55) <-> East core GROUND m2 ring (2283.5..2293.5)
add_power_strap(1130.0, 1138.0, 2283.5, 2293.5, 2671.0, (2664.0, 2668.0), 2661.0, 2701.0, "GROUND")

print(f"       Routed {len(PIN_ROUTES)} individual signal pads + 4 power straps ({pin_label_count} pin labels)")

# Read and instantiate silicon ID cell (OS0064) horizontally in bottom-left corner
id_layout = pya.Layout()
id_layout.dbu = DBU
id_layout.read(SILICON_ID_GDS)
id_top = id_layout.top_cell()
id_cell = chip_layout.create_cell(id_top.name)
id_cell.copy_tree(id_top)

os_x_dbu = int(round(SILICON_ID_X_UM / DBU))
os_y_dbu = int(round(SILICON_ID_Y_UM / DBU))
top_cell.insert(pya.CellInstArray(
    id_cell.cell_index(),
    pya.Trans(pya.Trans.R0, pya.Point(os_x_dbu, os_y_dbu))
))
id_bbox = id_top.bbox()
print(f"       Attached '{id_top.name}' ({id_bbox.width()*DBU:.1f} x {id_bbox.height()*DBU:.1f} um) "
      f"at ({SILICON_ID_X_UM:.1f}, {SILICON_ID_Y_UM:.1f}) um (R0 horizontal)")

# ─── Write output ─────────────────────────────────────────────────────────────
chip_layout.write(OUTPUT_GDS)

top_bbox   = top_cell.bbox()
chip_w_um  = top_bbox.width()  * DBU
chip_h_um  = top_bbox.height() * DBU

print(f"\n{'=' * 60}")
print(f"  [SUCCESS] Full-chip GDS assembled")
print(f"{'=' * 60}")
print(f"  Top cell   : async_fifo_chip")
print(f"  Chip size  : {chip_w_um:.1f} x {chip_h_um:.1f} um")
print(f"  Total cells: {chip_layout.cells()}")
print(f"")
print(f"  GDS File Location:")
print(f"  {OUTPUT_GDS}")
print(f"")
print(f"  To open in KLayout GUI:")
print(f"  klayout {OUTPUT_GDS}")
print(f"{'=' * 60}")
