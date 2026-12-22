#!/usr/bin/env python3
"""
export_layout_image.py — KLayout batch script (Asyn_FIFO)
Exports async_fifo_chip.gds as full-resolution PNG images inside Asyn_FIFO/9_gds_cdl/.

Outputs:
  async_fifo_chip.png      — Full chip (3000 x 3000 um padframe), 2048 x 2048 px
  async_fifo_core_zoom.png — Core + PDN ring zoom inside padframe, 1600 x 1600 px
"""
import os
import pya

OPT_DIR = "/labroot/OpenLane/Asyn_FIFO"
CHIP_GDS = f"{OPT_DIR}/9_gds_cdl/async_fifo_chip.gds"
LYP_FILE = "/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks/scl_cp8d/libs.tech/klayout/tech/scl_cp8d.lyp"
OUT_CHIP = f"{OPT_DIR}/9_gds_cdl/async_fifo_chip.png"
OUT_CORE = f"{OPT_DIR}/9_gds_cdl/async_fifo_core_zoom.png"

CHIP_W_UM = 3000.0
CHIP_H_UM = 3000.0

# Core die placed at offset (+226.0, +214.0) inside 3000x3000 padframe;
# Core rows (202.8..2347.8, 202.8..2357.55) + PDN rings span ~ (389.8..2612.8, 354.0..2642.0)
CORE_X0_UM = 370.0
CORE_Y0_UM = 340.0
CORE_X1_UM = 2630.0
CORE_Y1_UM = 2660.0

if not os.path.isfile(CHIP_GDS):
    raise FileNotFoundError(f"Chip GDS not found: {CHIP_GDS}")

lv = pya.LayoutView()
lv.load_layout(CHIP_GDS, True)
lv.max_hier()

if os.path.exists(LYP_FILE):
    lv.load_layer_props(LYP_FILE)

IMG_W = 2048
IMG_H = int(IMG_W * CHIP_H_UM / CHIP_W_UM)

lv.zoom_fit()
lv.save_image(OUT_CHIP, IMG_W, IMG_H)

core_box = pya.DBox(CORE_X0_UM, CORE_Y0_UM, CORE_X1_UM, CORE_Y1_UM)
lv.zoom_box(core_box)
lv.save_image(OUT_CORE, 1600, 1600)

print(f"[STAGE 13 DONE] Layout PNGs -> {OUT_CHIP} ({IMG_W}x{IMG_H}), {OUT_CORE} (1600x1600)")
