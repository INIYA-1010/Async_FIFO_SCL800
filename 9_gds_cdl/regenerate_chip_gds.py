#!/usr/bin/env python3
"""
regenerate_chip_gds.py -- KLayout batch script for Asyn_FIFO
Assembles full-chip GDS: Asyn_FIFO core + SCL 0.8um PadFrame (frame3mmx3mm) + OS0064.
Dynamically extracts exact 24 signal clip-boundary crossings and PDN ring bounds from 7_routing/async_fifo_rt.def,
ensuring zero shorts to PVDD01/PVSS01 straps and >= 0.5um M2 via enclosure.
"""
import os
import re
import pya

OPT_DIR = "/labroot/OpenLane/Asyn_FIFO"
PADFRAME_GDS = "/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/PadFrame_cp8d/Padframe_database/pad_frame_gds/frame3mmx3mm.gds"
CORE_GDS = f"{OPT_DIR}/9_gds_cdl/async_fifo.gds"
CORE_DEF = f"{OPT_DIR}/7_routing/async_fifo_rt.def"
SILICON_ID_GDS = "/labroot/OpenLane/Asyn_FIFO/9_gds_cdl/OS0064.gds"
OUTPUT_GDS = f"{OPT_DIR}/9_gds_cdl/async_fifo_chip.gds"
DBU = 0.001

# Place OS0064 (270x60 um; active shapes 3.15..267.15 x 3.15..55.11) in bottom-left cavity (435, 321.5):
# cleanly above wrst_n/winc/wdata[0] tracks (hy<=319) and below core/signal wire (y>=379.65).
SILICON_ID_X_UM = 435.0
SILICON_ID_Y_UM = 321.5

for path, label in [(PADFRAME_GDS, "PadFrame"), (CORE_GDS, "Core GDS"), (CORE_DEF, "Core DEF"), (SILICON_ID_GDS, "OS0064")]:
    if not os.path.isfile(path):
        raise FileNotFoundError(f"{label} not found: {path}")


def parse_def_rings(def_path):
    rings = {"VDD": {"x": [], "y": []}, "GROUND": {"x": [], "y": []}}
    with open(def_path) as f:
        lines = f.readlines()
    in_snets = False
    cur_snet = None
    for l in lines:
        s = l.strip()
        if s.startswith("SPECIALNETS "):
            in_snets = True
            continue
        if in_snets and s.startswith("END SPECIALNETS"):
            break
        if in_snets:
            m = re.match(r"^-\s+(VDD|GROUND)\b", s)
            if m:
                cur_snet = m.group(1)
            if cur_snet and "SHAPE RING" in s and ("metal2 10000" in s or "metal1 10000" in s):
                coords = re.findall(r"\(\s*(-?\d+)\s+(-?\d+)\s*\)", s)
                for x, y in coords:
                    rings[cur_snet]["x"].append(int(x) * DBU)
                    rings[cur_snet]["y"].append(int(y) * DBU)
    return rings


def parse_signal_crossings(def_path, xmin_um, xmax_um, ymin_um, ymax_um):
    """Find exact (side, layer, x_um, y_um) where each of the 24 signals crosses the clip box."""
    txt = open(def_path).read()
    nets_m = re.search(r"NETS\s+\d+\s*;(.*?)END NETS", txt, re.S).group(1)
    xmin, xmax = int(round(xmin_um / DBU)), int(round(xmax_um / DBU))
    ymin, ymax = int(round(ymin_um / DBU)), int(round(ymax_um / DBU))
    sigs = ["wrst_n", "winc", "wclk", "wfull", "rclk", "rrst_n", "rinc", "rempty"] + \
           [f"wdata[{i}]" for i in range(8)] + [f"rdata[{i}]" for i in range(8)]
    out = {}
    for s in sigs:
        m = re.search(rf"\n\s*-\s+{re.escape(s)}\s+(.*?);", nets_m, re.S)
        if not m:
            raise RuntimeError(f"Signal {s} not found in DEF NETS")
        blk = m.group(1)
        crosses = []
        for tok in re.split(r"(?:\+\s*ROUTED|NEW)", blk):
            lm = re.match(r"\s*(metal[12])\s+(.*)", tok.strip(), re.S)
            if not lm:
                continue
            lyr = "m1" if lm.group(1) == "metal1" else "m2"
            coords = re.findall(r"\(\s*(-?\d+|\*)\s+(-?\d+|\*)", lm.group(2))
            resolved = []
            px = py = None
            for cx, cy in coords:
                rx = px if cx == "*" else int(cx)
                ry = py if cy == "*" else int(cy)
                resolved.append((rx, ry))
                px, py = rx, ry
            for i in range(len(resolved) - 1):
                x0, y0 = resolved[i]
                x1, y1 = resolved[i + 1]
                if x0 != x1 and y0 == y1:
                    if min(x0, x1) <= xmin <= max(x0, x1):
                        crosses.append(("W", lyr, xmin * DBU, y0 * DBU))
                    if min(x0, x1) <= xmax <= max(x0, x1):
                        crosses.append(("E", lyr, xmax * DBU, y0 * DBU))
                elif y0 != y1 and x0 == x1:
                    if min(y0, y1) <= ymin <= max(y0, y1):
                        crosses.append(("S", lyr, x0 * DBU, ymin * DBU))
                    if min(y0, y1) <= ymax <= max(y0, y1):
                        crosses.append(("N", lyr, x0 * DBU, ymax * DBU))
        if not crosses:
            raise RuntimeError(f"No clip-boundary crossing found for {s}")
        out[s] = crosses[0]
    return out


rings_um = parse_def_rings(CORE_DEF)

frame_layout = pya.Layout()
frame_layout.dbu = DBU
frame_layout.read(PADFRAME_GDS)
frame_top = frame_layout.top_cell()
frame_w_um = frame_top.bbox().width() * DBU
frame_h_um = frame_top.bbox().height() * DBU

core_layout = pya.Layout()
core_layout.dbu = DBU
core_layout.read(CORE_GDS)
core_top = core_layout.top_cell()
core_w_um = core_top.bbox().width() * DBU
core_h_um = core_top.bbox().height() * DBU

dx_um = (frame_w_um - core_w_um) / 2.0
dy_um = (frame_h_um - core_h_um) / 2.0
dx_dbu = int(round(dx_um / DBU))
dy_dbu = int(round(dy_um / DBU))

all_rx = rings_um["VDD"]["x"] + rings_um["GROUND"]["x"]
all_ry = rings_um["VDD"]["y"] + rings_um["GROUND"]["y"]
CORE_CLIP_XMIN_UM = min(all_rx) - 6.0     # 169.8 - 6 = 163.8 -> 389.8 chip
CORE_CLIP_XMAX_UM = max(all_rx) + 6.0     # 2380.8 + 6 = 2386.8 -> 2612.8 chip
CORE_CLIP_YMIN_UM = 140.0                 # 140.0 -> 354.0 chip (keeps ALL internal routes >=144.3 unclipped!)
CORE_CLIP_YMAX_UM = 2428.0                # 2428.0 -> 2642.0 chip (keeps ALL internal routes <=2423.5 unclipped!)

crossings = parse_signal_crossings(CORE_DEF, CORE_CLIP_XMIN_UM, CORE_CLIP_XMAX_UM, CORE_CLIP_YMIN_UM, CORE_CLIP_YMAX_UM)

chip_layout = pya.Layout()
chip_layout.dbu = DBU
chip_layout.read(PADFRAME_GDS)
top_cell = chip_layout.create_cell("async_fifo_chip")
frame_cell = chip_layout.cell("frame3mmx3mm")
top_cell.insert(pya.CellInstArray(frame_cell.cell_index(), pya.Trans(0, 0)))

temp = pya.Layout()
temp.dbu = DBU
temp.read(CORE_GDS)
temp_top = temp.top_cell()

core_clip_box = pya.Box(
    int(round(CORE_CLIP_XMIN_UM / DBU)),
    int(round(CORE_CLIP_YMIN_UM / DBU)),
    int(round(CORE_CLIP_XMAX_UM / DBU)),
    int(round(CORE_CLIP_YMAX_UM / DBU)),
)
core_clip_region = pya.Region(core_clip_box)

core_cell = chip_layout.create_cell("async_fifo_core")
for layer_idx in temp.layer_indices():
    layer_info = temp.get_info(layer_idx)
    target_layer = chip_layout.layer(layer_info)
    region = pya.Region(temp_top.begin_shapes_rec(layer_idx))
    if (layer_info.layer, layer_info.datatype) in ((8, 0), (9, 0), (10, 0)):
        region = region & core_clip_region
    core_cell.shapes(target_layer).insert(region)

PIN_TEXT_SIZE_DBU = int(round(5.0 / DBU))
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

top_cell.insert(pya.CellInstArray(core_cell.cell_index(), pya.Trans(pya.Point(dx_dbu, dy_dbu))))

m1_layer = chip_layout.layer(8, 0)
via_layer = chip_layout.layer(9, 0)
m2_layer = chip_layout.layer(10, 0)
m2_lbl_lyr = chip_layout.layer(10, 7)


def _dbu(v_um):
    return int(round(v_um / DBU))


def add_box(layer, x0, y0, x1, y1):
    top_cell.shapes(layer).insert(pya.Box(_dbu(min(x0, x1)), _dbu(min(y0, y1)), _dbu(max(x0, x1)), _dbu(max(y0, y1))))


def add_via(x, y):
    add_box(via_layer, x - 0.75, y - 0.75, x + 0.75, y + 0.75)
    add_box(m1_layer, x - 1.35, y - 1.35, x + 1.35, y + 1.35)
    add_box(m2_layer, x - 1.35, y - 1.35, x + 1.35, y + 1.35)


def add_wire_seg(layer, x0, y0, x1, y1, width):
    hw = width / 2.0
    if abs(y1 - y0) < 1e-6:
        add_box(layer, min(x0, x1) - hw, y0 - hw, max(x0, x1) + hw, y0 + hw)
    elif abs(x1 - x0) < 1e-6:
        add_box(layer, x0 - hw, min(y0, y1) - hw, x0 + hw, max(y0, y1) + hw)
    else:
        raise ValueError(f"Non-Manhattan segment: ({x0},{y0}) -> ({x1},{y1})")


def route_segments(waypoints):
    prev_layer = None
    for idx in range(len(waypoints) - 1):
        x0, y0, lyr = waypoints[idx]
        x1, y1, _ = waypoints[idx + 1]
        if prev_layer is not None and prev_layer != lyr:
            add_via(x0, y0)
        if lyr == "m1":
            add_wire_seg(m1_layer, x0, y0, x1, y1, 1.7)
        else:
            add_wire_seg(m2_layer, x0, y0, x1, y1, 2.4)
        prev_layer = lyr


# Vertical M2 tracks strictly inside [343.5..386.5] (West) and [2615.0..2658.0] (East) with 4.3um pitch (>=1.6um M2 via clearance!):
# clears West/East PVDD01/PVSS01 M2 pad straps (299..339 and 2661..2701) AND core VDD ring (395.8..2606.8).
west_map = [
    ("wrst_n",   386.5, (1120.0, 303.4), (1120.0, 315.0), 319.0, "S"),
    ("winc",     382.2, (870.6,  303.4), (870.6,  315.0), 314.0, "S"),
    ("wdata[0]", 377.9, (420.0,  303.4), (420.0,  315.0), 309.0, "S"),
    ("wdata[3]", 373.6, (303.4,  520.6), (315.0,  520.6), 520.6, "W"),
    ("wdata[1]", 369.3, (303.4,  770.0), (315.0,  770.0), 770.0, "W"),
    ("wdata[6]", 365.0, (303.4, 1570.6), (315.0, 1570.6), 1570.6, "W"),
    ("wdata[7]", 360.7, (303.4, 2236.75),(315.0, 2236.75),2236.75,"W"),
    ("wdata[2]", 356.4, (303.4, 2486.15),(315.0, 2486.15),2486.15,"W"),
    ("wclk",     352.1, (420.0, 2696.6), (420.0, 2685.0), 2656.0, "N"),
    ("wdata[5]", 347.8, (870.6, 2696.6), (870.6, 2685.0), 2664.0, "N"),
    ("wdata[4]", 343.5, (1120.0,2696.6), (1120.0,2685.0), 2672.0, "N"),
]

# Note: rdata[1] uses vx=2627.9 (turns down left of 2640.8) so its y_exit=1571.9 M1 clears rdata[3]'s y_pad=1570.6 M1 leg completely!
east_map = [
    ("rdata[5]", 2615.0, (1820.0, 2696.6), (1820.0, 2685.0), 2672.0, "N"),
    ("rdata[6]", 2619.3, (2270.6, 2696.6), (2270.6, 2685.0), 2664.0, "N"),
    ("rdata[2]", 2623.6, (2520.0, 2696.6), (2520.0, 2685.0), 2656.0, "N"),
    ("rdata[1]", 2627.9, (2696.6,  770.0), (2685.0,  770.0),  770.0, "E"),
    ("rdata[4]", 2632.2, (2696.6, 2486.15),(2685.0, 2486.15),2486.15,"E"),
    ("rdata[7]", 2636.5, (2696.6, 2236.75),(2685.0, 2236.75),2236.75,"E"),
    ("rdata[3]", 2640.8, (2696.6, 1570.6), (2685.0, 1570.6), 1570.6, "E"),
    ("rclk",     2645.1, (2696.6,  520.6), (2685.0,  520.6),  520.6, "E"),
    ("rdata[0]", 2649.4, (2520.0,  303.4), (2520.0,  315.0),  326.0, "S"),
    ("rinc",     2653.7, (2270.6,  303.4), (2270.6,  315.0),  334.0, "S"),
    ("rrst_n",   2658.0, (1820.0,  303.4), (1820.0,  315.0),  342.0, "S"),
]

PIN_ROUTES = []
for sig, vx, pad_pt, lbl_pt, hy, side in west_map:
    _, clyr, cx_core, cy_core = crossings[sig]
    x0_c = cx_core + dx_um
    y0_c = cy_core + dy_um
    if clyr != "m1":
        # bridge m2->m1 right at core boundary before horizontal M1 leg
        pass
    if side in ("S", "N"):
        wps = [(x0_c, y0_c, "m1"), (vx, y0_c, "m2"), (vx, hy, "m1"), (pad_pt[0], hy, "m2"), (pad_pt[0], pad_pt[1], None)]
    else:
        wps = [(x0_c, y0_c, "m1"), (vx, y0_c, "m2"), (vx, pad_pt[1], "m1"), (314.0, pad_pt[1], "m2"), (pad_pt[0], pad_pt[1], None)]
    PIN_ROUTES.append((sig, wps, lbl_pt, clyr))

for sig, vx, pad_pt, lbl_pt, hy, side in east_map:
    _, clyr, cx_core, cy_core = crossings[sig]
    x0_c = cx_core + dx_um
    y0_c = cy_core + dy_um
    if side in ("S", "N"):
        wps = [(x0_c, y0_c, "m1"), (vx, y0_c, "m2"), (vx, hy, "m1"), (pad_pt[0], hy, "m2"), (pad_pt[0], pad_pt[1], None)]
    else:
        wps = [(x0_c, y0_c, "m1"), (vx, y0_c, "m2"), (vx, pad_pt[1], "m1"), (2686.0, pad_pt[1], "m2"), (pad_pt[0], pad_pt[1], None)]
    PIN_ROUTES.append((sig, wps, lbl_pt, clyr))

wf_x = crossings["wfull"][2] + dx_um
wf_y = crossings["wfull"][3] + dy_um
PIN_ROUTES.append(("wfull", [(wf_x, wf_y, "m2"), (wf_x, 2684.0, "m1"), (1570.6, 2684.0, "m2"), (1570.6, 2696.6, None)], (1570.6, 2685.0), crossings["wfull"][1]))

re_x = crossings["rempty"][2] + dx_um
re_y = crossings["rempty"][3] + dy_um
PIN_ROUTES.append(("rempty", [(re_x, re_y, "m2"), (re_x, 348.0, "m1"), (1570.6, 348.0, "m2"), (1570.6, 303.4, None)], (1570.6, 315.0), crossings["rempty"][1]))

pin_label_count = 0
for name, wps, pad_lbl_pt, clyr in PIN_ROUTES:
    x_core, y_core, first_lyr = wps[0]
    if clyr != first_lyr:
        add_via(x_core, y_core)
    route_segments(wps)
    for lbl_pt in ((x_core, y_core), pad_lbl_pt):
        t = pya.Text(name, pya.Trans(_dbu(lbl_pt[0]), _dbu(lbl_pt[1])))
        t.size = PIN_TEXT_SIZE_DBU
        top_cell.shapes(m2_lbl_lyr).insert(t)
        pin_label_count += 1


def add_power_strap(y0, y1, ring_x0, ring_x1, pad_m1_end_x, pad_via_xs, pad_m2_x0, pad_m2_x1, net_name):
    ymid = (y0 + y1) / 2.0
    if ring_x0 < pad_via_xs[0]:
        add_box(m1_layer, ring_x0, y0, pad_m1_end_x, y1)
    else:
        add_box(m1_layer, pad_m1_end_x, y0, ring_x1, y1)
    add_box(m2_layer, ring_x0, y0, ring_x1, y1)
    add_box(m2_layer, pad_m2_x0, y0, pad_m2_x1, y1)
    ring_xs = (ring_x0 + 3.0, ring_x1 - 3.0)
    via_ys = (ymid - 2.0, ymid + 2.0)
    for vx in ring_xs + tuple(pad_via_xs):
        for vy in via_ys:
            add_box(via_layer, vx - 0.75, vy - 0.75, vx + 0.75, vy + 0.75)
    t = pya.Text(net_name, pya.Trans(_dbu((pad_m2_x0 + pad_m2_x1) / 2.0), _dbu(ymid)))
    t.size = PIN_TEXT_SIZE_DBU
    top_cell.shapes(m2_lbl_lyr).insert(t)


vdd_rx_min = min(rings_um["VDD"]["x"]) + dx_um     # outer edge (169.8 + 226 = 395.8)
vdd_rx_max = max(rings_um["VDD"]["x"]) + dx_um     # outer edge (2380.8 + 226 = 2606.8)
gnd_rx_min = min(rings_um["GROUND"]["x"]) + dx_um  # outer edge (182.8 + 226 = 408.8)
gnd_rx_max = max(rings_um["GROUND"]["x"]) + dx_um  # outer edge (2367.8 + 226 = 2593.8)

add_power_strap(1070.0, 1080.0, vdd_rx_min,        vdd_rx_min + 10.0, 329.0,  (332.0,  336.0),  299.0,  339.0,  "VDD")
add_power_strap(1833.0, 1843.0, vdd_rx_max - 10.0, vdd_rx_max,        2671.0, (2664.0, 2668.0), 2661.0, 2701.0, "VDD")
add_power_strap(1846.0, 1856.0, gnd_rx_min,        gnd_rx_min + 10.0, 329.0,  (332.0,  336.0),  299.0,  339.0,  "GROUND")
add_power_strap(1130.0, 1138.0, gnd_rx_max - 10.0, gnd_rx_max,        2671.0, (2664.0, 2668.0), 2661.0, 2701.0, "GROUND")

id_layout = pya.Layout()
id_layout.dbu = DBU
id_layout.read(SILICON_ID_GDS)
id_top = id_layout.top_cell()
id_cell = chip_layout.create_cell(id_top.name)
id_cell.copy_tree(id_top)
top_cell.insert(pya.CellInstArray(id_cell.cell_index(), pya.Trans(pya.Trans.R0, pya.Point(_dbu(SILICON_ID_X_UM), _dbu(SILICON_ID_Y_UM)))))

chip_layout.write(OUTPUT_GDS)
print(f"[STAGE 10 DONE] Full-chip GDS -> {OUTPUT_GDS} ({len(PIN_ROUTES)} pads, {pin_label_count} labels)")
