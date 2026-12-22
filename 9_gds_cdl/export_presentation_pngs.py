#!/usr/bin/env python3
"""
Generate all 11 high-resolution KLayout layout PNG screenshots under:
  /labroot/OpenLane/Asyn_FIFO/layout_screenshots/
    01_complete_chip_layout.png
    02_io_pad_ring_and_core.png
    03_standard_cell_placement.png
    04_four_dff11_registers.png
    05_clock_routing.png
    06_vdd_ground_power_distribution.png
    07_metal1_routing.png
    08_metal2_routing.png
    cts/
      01_cts_complete_chip_layout.png
      02_cts_four_registers_and_clock.png
      03_cts_clock_tree_routing.png
"""
import os
import re
import subprocess
import tempfile

DESIGN_DIR = "/labroot/OpenLane/Asyn_FIFO"
PDK_ROOT = "/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks"
PDK = "scl_cp8d"
PDK_DIR = f"{PDK_ROOT}/{PDK}"

CORE_GDS = f"{DESIGN_DIR}/9_gds_cdl/async_fifo.gds"
CHIP_GDS = f"{DESIGN_DIR}/9_gds_cdl/async_fifo_chip.gds"
RT_DEF = f"{DESIGN_DIR}/7_routing/async_fifo_rt.def"
PADFRAME_GDS = "/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/PadFrame_cp8d/Padframe_database/pad_frame_gds/frame3mmx3mm.gds"
SILICON_ID_GDS = f"{DESIGN_DIR}/9_gds_cdl/OS0064.gds"
DEF2GDS_PY = f"{DESIGN_DIR}/9_gds_cdl/def2gds.py"
LYP_FILE = f"{PDK_DIR}/libs.tech/klayout/tech/scl_cp8d.lyp"

TECH_LEF = f"{PDK_DIR}/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
CELL_LEFS = ",".join([
    f"{PDK_DIR}/libs.ref/digital_cp8d/lef/core_cp8d.lef",
    f"{PDK_DIR}/libs.ref/digital_cp8d/lef/corner_cp8d.lef",
    f"{PDK_DIR}/libs.ref/digital_cp8d/lef/pads_cp8d.lef",
])
IN_GDS = ",".join([
    f"{PDK_DIR}/libs.ref/digital_cp8d/gds/std_cells_cp8d.gds",
    f"{PDK_DIR}/libs.ref/digital_cp8d/gds/pads_cp8d.gds",
    f"{PDK_DIR}/libs.ref/digital_cp8d/gds/CORNER.gds",
])
LAYER_MAP = f"{PDK_DIR}/libs.tech/klayout/tech/scl_cp8d.map"

OUT_DIR = f"{DESIGN_DIR}/layout_screenshots"
CTS_DIR = f"{OUT_DIR}/cts"
os.makedirs(CTS_DIR, exist_ok=True)


def filter_def(src_def: str, out_def: str, keep_mode: str) -> None:
    """
    keep_mode:
      'clock_plus_pdn' -> keep COMPONENTS + SPECIALNETS + clock NETS only (CTS-routed view)
      'clock_only'     -> keep clock NETS only (no SPECIALNETS)
      'pdn_only'       -> keep SPECIALNETS only (no NETS)
    """
    txt = open(src_def).read()
    nets_start = txt.find("\nNETS ")
    nets_end = txt.find("\nEND NETS")
    assert nets_start != -1 and nets_end != -1
    head = txt[:nets_start]
    tail = txt[nets_end + len("\nEND NETS"):]

    if keep_mode == "pdn_only":
        new_nets = "\nNETS 0 ;\nEND NETS"
    else:
        nets_body = txt[nets_start + 1:nets_end]
        blocks = []
        cur = []
        in_hdr = True
        for line in nets_body.splitlines():
            if in_hdr:
                if line.strip().startswith("- "):
                    in_hdr = False
                    cur = [line]
                continue
            if line.strip().startswith("- "):
                blocks.append("\n".join(cur))
                cur = [line]
            else:
                cur.append(line)
        if cur:
            blocks.append("\n".join(cur))
        clk_blocks = []
        for b in blocks:
            m = re.match(r"^\s*-\s+(\S+)", b)
            if m and any(k in m.group(1).lower() for k in ("clk", "clkw", "clkr")):
                clk_blocks.append(b)
        new_nets = f"\nNETS {len(clk_blocks)} ;\n" + "\n".join(clk_blocks) + "\nEND NETS"

    out_txt = head + new_nets + tail
    if keep_mode == "clock_only":
        s_start = out_txt.find("\nSPECIALNETS ")
        s_end = out_txt.find("\nEND SPECIALNETS")
        if s_start != -1 and s_end != -1:
            out_txt = out_txt[:s_start] + "\nSPECIALNETS 0 ;\nEND SPECIALNETS" + out_txt[s_end + len("\nEND SPECIALNETS"):]
    open(out_def, "w").write(out_txt)


def run_def2gds(in_def: str, out_gds: str) -> None:
    cmd = [
        "klayout", "-b", "-zz",
        "-rd", f"in_def={in_def}",
        "-rd", f"out_gds={out_gds}",
        "-rd", f"tech_lef={TECH_LEF}",
        "-rd", f"cell_lefs={CELL_LEFS}",
        "-rd", f"in_gds={IN_GDS}",
        "-rd", f"layer_map={LAYER_MAP}",
        "-r", DEF2GDS_PY,
    ]
    subprocess.run(cmd, check=True)


KLAYOUT_RENDER_SCRIPT = r'''
import os
import pya

WORK = work_dir
OUT_DIR = out_dir
CTS_DIR = cts_dir
LYP = lyp_file
CORE_GDS = core_gds
CHIP_GDS = chip_gds
PADFRAME_GDS = padframe_gds
SILICON_ID_GDS = silicon_id_gds
CTS_CORE_GDS = os.path.join(WORK, "cts_core.gds")
CLK_ONLY_GDS = os.path.join(WORK, "clk_only_core.gds")
PDN_ONLY_GDS = os.path.join(WORK, "pdn_only_core.gds")

def apply_lyp(lv):
    if os.path.exists(LYP):
        lv.load_layer_props(LYP)

def show_only_layers(lv, keep_tuples):
    # keep_tuples: set of (layer, datatype)
    it = lv.begin_layers()
    while not it.at_end():
        lp = it.current()
        lp.visible = ((lp.source_layer, lp.source_datatype) in keep_tuples)
        it.next()

def render_view(gds_path, out_png, w, h, box=None, keep_layers=None, max_hier=True):
    lv = pya.LayoutView()
    lv.load_layout(gds_path, True)
    if max_hier:
        lv.max_hier()
    apply_lyp(lv)
    if keep_layers is not None:
        show_only_layers(lv, keep_layers)
    if box is None:
        lv.zoom_fit()
    else:
        lv.zoom_box(box)
    lv.save_image(out_png, w, h)
    print("Saved:", out_png)

# 1. 01_complete_chip_layout.png
render_view(CHIP_GDS, os.path.join(OUT_DIR, "01_complete_chip_layout.png"), 2048, 2048)

# 2. 02_io_pad_ring_and_core.png (SW padring, I/O buses, VDD strap, OS0064 & core corner)
render_view(CHIP_GDS, os.path.join(OUT_DIR, "02_io_pad_ring_and_core.png"), 2048, 2048,
            box=pya.DBox(0.0, 0.0, 1420.0, 1420.0))

# 3. 03_standard_cell_placement.png (from CTS core so cell rows & channels are crisp without signal M2 clutter)
render_view(CTS_CORE_GDS, os.path.join(OUT_DIR, "03_standard_cell_placement.png"), 1800, 1800,
            box=pya.DBox(900.0, 1800.0, 1450.0, 2350.0))

# 4. 04_four_dff11_registers.png (exact 4 DFFL11 cluster: _1039_, _1103_, _1034_, _1027_ + neighbors)
render_view(CORE_GDS, os.path.join(OUT_DIR, "04_four_dff11_registers.png"), 1800, 1200,
            box=pya.DBox(1035.0, 2055.0, 1365.0, 2175.0))

# 7. 07_metal1_routing.png (Core M1 only)
render_view(CORE_GDS, os.path.join(OUT_DIR, "07_metal1_routing.png"), 2048, 2048,
            box=pya.DBox(140.0, 140.0, 2410.0, 2430.0),
            keep_layers={(8, 0), (8, 7), (28, 0)})

# 8. 08_metal2_routing.png (Core M2 + Via only)
render_view(CORE_GDS, os.path.join(OUT_DIR, "08_metal2_routing.png"), 2048, 2048,
            box=pya.DBox(140.0, 140.0, 2410.0, 2430.0),
            keep_layers={(10, 0), (10, 7), (9, 0), (28, 0)})

# Build pure clock-only layout (top-level clock wire polygons + VIA_M2_M1 + cell NWell/outline reference)
def build_pure_clock_gds(out_gds, include_padframe=False):
    src = pya.Layout(); src.read(CLK_ONLY_GDS)
    stc = src.top_cell()
    dst = pya.Layout(); dst.dbu = src.dbu
    tc = dst.create_cell("clock_tree_view")
    m1_i = src.find_layer(8, 0); via_i = src.find_layer(9, 0); m2_i = src.find_layer(10, 0)
    nw_i = src.find_layer(1, 0); pr_i = src.find_layer(28, 0)
    dm1 = dst.layer(8, 0); dvia = dst.layer(9, 0); dm2 = dst.layer(10, 0)
    dnw = dst.layer(1, 0); dpr = dst.layer(28, 0); dml = dst.layer(10, 7)

    dx, dy = (226000, 214000) if include_padframe else (0, 0)
    tr = pya.Trans(dx, dy)

    # Copy top-cell M1/M2 shapes (clock nets only!) + VIA_M2_M1 instances flattened into core coords
    for si, di in ((m1_i, dm1), (via_i, dvia), (m2_i, dm2)):
        if si is not None:
            for sh in stc.shapes(si).each():
                tc.shapes(di).insert(sh.polygon.transformed(tr) if sh.is_polygon() else sh)
    for inst in stc.each_inst():
        if inst.cell.name == "VIA_M2_M1":
            it = inst.trans
            for si, di in ((m1_i, dm1), (via_i, dvia), (m2_i, dm2)):
                if si is not None:
                    for sh in inst.cell.shapes(si).each():
                        if sh.is_box() or sh.is_polygon() or sh.is_path():
                            tc.shapes(di).insert(sh.polygon.transformed(tr * it))
        else:
            # Draw subtle NWell / boundary outline for context
            if pr_i is not None:
                for sh in inst.cell.shapes(pr_i).each():
                    if sh.is_box() or sh.is_polygon():
                        tc.shapes(dpr).insert(sh.polygon.transformed(tr * inst.trans))
            if nw_i is not None:
                for sh in inst.cell.shapes(nw_i).each():
                    if sh.is_box() or sh.is_polygon():
                        tc.shapes(dnw).insert(sh.polygon.transformed(tr * inst.trans))

    if include_padframe:
        # Also include padframe outlines + WCLK/RCLK pad wires from CHIP_GDS top cell
        pf = pya.Layout(); pf.read(PADFRAME_GDS)
        ptc = pf.top_cell()
        p_pr = pf.find_layer(28, 0); p_pad = pf.find_layer(11, 0)
        dp = dst.layer(11, 0)
        for li_s, li_d in ((p_pr, dpr), (p_pad, dp)):
            if li_s is not None:
                it = ptc.begin_shapes_rec(li_s)
                while not it.at_end():
                    tc.shapes(li_d).insert(it.shape().polygon.transformed(it.trans()))
                    it.next()
        # Add WCLK and RCLK external chip-to-pad tracks from regenerate_chip_gds coordinates
        # wclk: (389.8, 1344.5) -> (352.1, 1344.5) -> (352.1, 2656.0) -> (420.0, 2656.0) -> (420.0, 2696.6)
        def seg(dl, x0, y0, x1, y1, w):
            hw = int(round(w * 500))
            b = pya.Box(int(round(min(x0,x1)*1000))-hw, int(round(min(y0,y1)*1000))-hw,
                        int(round(max(x0,x1)*1000))+hw, int(round(max(y0,y1)*1000))+hw)
            tc.shapes(dl).insert(b)
        def via_box(x, y):
            cx, cy = int(round(x*1000)), int(round(y*1000))
            tc.shapes(dm1).insert(pya.Box(cx-1250, cy-1250, cx+1250, cy+1250))
            tc.shapes(dvia).insert(pya.Box(cx-750, cy-750, cx+750, cy+750))
            tc.shapes(dm2).insert(pya.Box(cx-1250, cy-1250, cx+1250, cy+1250))
        # Read actual wclk / rclk chip routes directly from CHIP_GDS M1/M2? Better: read labels in CHIP_GDS!
        ch = pya.Layout(); ch.read(CHIP_GDS); cht = ch.top_cell()
        cm1 = ch.find_layer(8,0); cm2 = ch.find_layer(10,0); cvia = ch.find_layer(9,0); cml = ch.find_layer(10,7)
        for sh in cht.shapes(cml).each():
            if sh.is_text() and sh.text.string in ("wclk", "rclk"):
                tc.shapes(dml).insert(sh.text)
                # also grab chip top-cell wires interacting with clock text
                pt = pya.Region(pya.Box(sh.text.x-2000, sh.text.y-2000, sh.text.x+2000, sh.text.y+2000))
                # trace connected chip top-cell M1/M2 for this clock pin
                top_m1 = pya.Region(cht.shapes(cm1)); top_m2 = pya.Region(cht.shapes(cm2)); top_v = pya.Region(cht.shapes(cvia))
                cset = pt
                for _ in range(8):
                    cset = (top_m1 | top_m2).interacting(cset)
                for p in (top_m1 & cset).each(): tc.shapes(dm1).insert(p)
                for p in (top_m2 & cset).each(): tc.shapes(dm2).insert(p)
                for p in (top_v.interacting(cset)).each(): tc.shapes(dvia).insert(p)
    dst.write(out_gds)

clk_chip_gds = os.path.join(WORK, "pure_clock_chip.gds")
clk_core_gds = os.path.join(WORK, "pure_clock_core.gds")
build_pure_clock_gds(clk_chip_gds, include_padframe=True)
build_pure_clock_gds(clk_core_gds, include_padframe=False)

# 5. 05_clock_routing.png (Clock routing across pads + core)
render_view(clk_chip_gds, os.path.join(OUT_DIR, "05_clock_routing.png"), 2048, 2048)

# cts/03_cts_clock_tree_routing.png (Core-wide CTS clock tree routing only)
render_view(clk_core_gds, os.path.join(CTS_DIR, "03_cts_clock_tree_routing.png"), 2048, 2048,
            box=pya.DBox(140.0, 140.0, 2410.0, 2430.0))

# 6. 06_vdd_ground_power_distribution.png (VDD + GROUND core PDN + padring power + straps + followpins)
def build_pdn_chip_gds(out_gds):
    pdn_c = pya.Layout(); pdn_c.read(PDN_ONLY_GDS); pct = pdn_c.top_cell()
    ch = pya.Layout(); ch.read(CHIP_GDS); cht = ch.top_cell()
    dst = pya.Layout(); dst.dbu = ch.dbu
    tc = dst.create_cell("pdn_view")
    dm1 = dst.layer(8, 0); dvia = dst.layer(9, 0); dm2 = dst.layer(10, 0)
    dpr = dst.layer(28, 0); dml = dst.layer(10, 7); dpad = dst.layer(11, 0)

    # 1. Core SPECIALNETS (VDD/GROUND rings + 43 followpins + VIA) shifted (+226, +214)
    tr = pya.Trans(226000, 214000)
    for lid, d_lid in ((pdn_c.find_layer(8,0), dm1), (pdn_c.find_layer(9,0), dvia), (pdn_c.find_layer(10,0), dm2)):
        if lid is not None:
            for sh in pct.shapes(lid).each():
                tc.shapes(d_lid).insert(sh.polygon.transformed(tr) if (sh.is_box() or sh.is_polygon()) else sh)
            for inst in pct.each_inst():
                if inst.cell.name == "VIA_M2_M1":
                    for sh in inst.cell.shapes(lid).each():
                        if sh.is_box() or sh.is_polygon():
                            tc.shapes(d_lid).insert(sh.polygon.transformed(tr * inst.trans))

    # 2. Padframe outlines + PVDD01 / PVSS01 + outer power ring bars + 4 power straps in CHIP_GDS
    # Extract connected components on (M1|M2) in CHIP_GDS seeded from "VDD" and "GROUND" labels!
    cm1 = ch.find_layer(8,0); cm2 = ch.find_layer(10,0); cvia = ch.find_layer(9,0); cml = ch.find_layer(10,7)
    cpr = ch.find_layer(28,0); cpad = ch.find_layer(11,0)
    # Include pad/cell outlines from chip top cell
    for li_s, li_d in ((cpr, dpr), (cpad, dpad)):
        if li_s is not None:
            it = cht.begin_shapes_rec(li_s)
            while not it.at_end():
                if it.shape().is_box() or it.shape().is_polygon():
                    tc.shapes(li_d).insert(it.shape().polygon.transformed(it.trans()))
                it.next()
    # Grab padframe power buses & straps connected to VDD/GROUND text in CHIP_GDS (recursively in padframe only!)
    seed = pya.Region()
    for sh in cht.shapes(cml).each():
        if sh.is_text() and sh.text.string in ("VDD", "GROUND"):
            tc.shapes(dml).insert(sh.text)
            seed.insert(pya.Box(sh.text.x-2000, sh.text.y-2000, sh.text.x+2000, sh.text.y+2000))
    # Also seed core ring corners so everything merges smoothly
    seed.insert(pya.Box(396000, 384000, 415000, 405000))
    # Collect M1/M2/Via in padframe + chip top cell (excluding async_fifo_core internal non-PDN)
    pf_m1 = pya.Region(); pf_m2 = pya.Region(); pf_v = pya.Region()
    for inst in cht.each_inst():
        if inst.cell.name == "async_fifo_core": continue
        for li_s, reg in ((cm1, pf_m1), (cm2, pf_m2), (cvia, pf_v)):
            if li_s is not None:
                it = inst.cell.begin_shapes_rec(li_s)
                while not it.at_end():
                    if it.shape().is_box() or it.shape().is_polygon():
                        reg.insert(it.shape().polygon.transformed(pya.ICplxTrans(inst.trans) * it.trans()))
                    it.next()
    for sh in cht.shapes(cm1).each():
        if sh.is_box() or sh.is_polygon(): pf_m1.insert(sh.polygon)
    for sh in cht.shapes(cm2).each():
        if sh.is_box() or sh.is_polygon(): pf_m2.insert(sh.polygon)
    for sh in cht.shapes(cvia).each():
        if sh.is_box() or sh.is_polygon(): pf_v.insert(sh.polygon)
    pf_m1.merge(); pf_m2.merge(); pf_v.merge()
    # Add core PDN M1/M2 so straps trace through
    core_m1 = pya.Region(tc.shapes(dm1)); core_m2 = pya.Region(tc.shapes(dm2))
    all_c = seed | core_m1 | core_m2
    for _ in range(10):
        all_c = (pf_m1 | pf_m2 | pf_v | all_c).interacting(all_c)
    for p in (pf_m1 & all_c).each(): tc.shapes(dm1).insert(p)
    for p in (pf_m2 & all_c).each(): tc.shapes(dm2).insert(p)
    for p in (pf_v & all_c).each(): tc.shapes(dvia).insert(p)
    dst.write(out_gds)

pdn_chip_gds = os.path.join(WORK, "pdn_chip_view.gds")
build_pdn_chip_gds(pdn_chip_gds)
render_view(pdn_chip_gds, os.path.join(OUT_DIR, "06_vdd_ground_power_distribution.png"), 2048, 2048)

# Assemble CTS Complete Chip GDS (cts_core + padframe + WCLK/RCLK/power straps + OS0064)
def build_cts_chip_gds(out_gds):
    ch = pya.Layout(); ch.read(CHIP_GDS); cht = ch.top_cell()
    cts_c = pya.Layout(); cts_c.read(CTS_CORE_GDS); ctc = cts_c.top_cell()
    # Replace async_fifo_core in CHIP_GDS with CTS_CORE_GDS content, and keep ONLY straps + WCLK/RCLK chip routes!
    core_inst = None
    for inst in cht.each_inst():
        if inst.cell.name == "async_fifo_core":
            core_cell = inst.cell
            core_cell.clear()
            core_cell.copy_tree(ctc)
            break
    # Remove signal wires in top cell except power straps and wclk/rclk wires
    cm1 = ch.find_layer(8,0); cm2 = ch.find_layer(10,0); cvia = ch.find_layer(9,0); cml = ch.find_layer(10,7)
    keep_seed = pya.Region()
    for sh in cht.shapes(cml).each():
        if sh.is_text() and sh.text.string in ("wclk", "rclk", "VDD", "GROUND"):
            keep_seed.insert(pya.Box(sh.text.x-2000, sh.text.y-2000, sh.text.x+2000, sh.text.y+2000))
    top_m1 = pya.Region(cht.shapes(cm1)); top_m2 = pya.Region(cht.shapes(cm2)); top_v = pya.Region(cht.shapes(cvia))
    cset = keep_seed
    for _ in range(8):
        cset = (top_m1 | top_m2).interacting(cset)
    # Replace top_m1/top_m2/top_v
    cht.shapes(cm1).clear(); cht.shapes(cm2).clear(); cht.shapes(cvia).clear()
    for p in (top_m1 & cset).each(): cht.shapes(cm1).insert(p)
    for p in (top_m2 & cset).each(): cht.shapes(cm2).insert(p)
    for p in (top_v.interacting(cset)).each(): cht.shapes(cvia).insert(p)
    ch.write(out_gds)

cts_chip_gds = os.path.join(WORK, "cts_chip.gds")
build_cts_chip_gds(cts_chip_gds)

# cts/01_cts_complete_chip_layout.png
render_view(cts_chip_gds, os.path.join(CTS_DIR, "01_cts_complete_chip_layout.png"), 2048, 2048)

# cts/02_cts_four_registers_and_clock.png (Zoom on the 4 DFFL11 registers + clkbuf_4_13_0_wclk + clknet_4_13_0_wclk)
render_view(CTS_CORE_GDS, os.path.join(CTS_DIR, "02_cts_four_registers_and_clock.png"), 1800, 1200,
            box=pya.DBox(1035.0, 2055.0, 1365.0, 2175.0))
'''


def main() -> None:
    with tempfile.TemporaryDirectory(prefix="asyn_fifo_png_") as tmp:
        cts_def = os.path.join(tmp, "cts_core.def")
        clk_def = os.path.join(tmp, "clk_only.def")
        pdn_def = os.path.join(tmp, "pdn_only.def")
        filter_def(RT_DEF, cts_def, "clock_plus_pdn")
        filter_def(RT_DEF, clk_def, "clock_only")
        filter_def(RT_DEF, pdn_def, "pdn_only")

        run_def2gds(cts_def, os.path.join(tmp, "cts_core.gds"))
        run_def2gds(clk_def, os.path.join(tmp, "clk_only_core.gds"))
        run_def2gds(pdn_def, os.path.join(tmp, "pdn_only_core.gds"))

        render_py = os.path.join(tmp, "render_all.py")
        open(render_py, "w").write(KLAYOUT_RENDER_SCRIPT)
        subprocess.run([
            "klayout", "-b", "-zz",
            "-rd", f"work_dir={tmp}",
            "-rd", f"out_dir={OUT_DIR}",
            "-rd", f"cts_dir={CTS_DIR}",
            "-rd", f"lyp_file={LYP_FILE}",
            "-rd", f"core_gds={CORE_GDS}",
            "-rd", f"chip_gds={CHIP_GDS}",
            "-rd", f"padframe_gds={PADFRAME_GDS}",
            "-rd", f"silicon_id_gds={SILICON_ID_GDS}",
            "-r", render_py,
        ], check=True)
    print("ALL 11 SCREENSHOTS GENERATED CLEANLY IN", OUT_DIR)


if __name__ == "__main__":
    main()
