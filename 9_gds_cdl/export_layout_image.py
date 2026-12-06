#!/usr/bin/env python3
"""
export_layout_image.py  —  KLayout batch script
Exports async_fifo_chip.gds as full-resolution PNG images.

Outputs:
  async_fifo_chip.png      — Full chip (3mm x 3mm padframe), 2048px wide
  async_fifo_core_zoom.png — Core zoom (logic area inside padframe), 1600px

Run with:
  klayout -b -zz -r export_layout_image.py
"""
import pya
import os

# ─── File paths ───────────────────────────────────────────────────────────────
CHIP_GDS = "/labroot/OpenLane/async_fifo_scl800/9_gds_cdl/async_fifo_chip.gds"
LYP_FILE = "/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks/scl_cp8d/libs.tech/klayout/tech/scl_cp8d.lyp"
OUT_CHIP = "/labroot/OpenLane/async_fifo_scl800/9_gds_cdl/async_fifo_chip.png"
OUT_CORE = "/labroot/OpenLane/async_fifo_scl800/9_gds_cdl/async_fifo_core_zoom.png"

# ─── Chip dimensions ──────────────────────────────────────────────────────────
# Full chip (padframe frame3mmx3mm): 3000 x 3000 um
# Core die: 2548 x 2572 um (centered within padframe)
# Core die center at (2548/2, 2572/2) = (1274, 1286) um in die coords
# PadFrame center: (1500, 1500) um
# Offset: core placed at (1500-1274, 1500-1286) = (226, 214) um within padframe
# Core logic (503.1 to 2047.5, 507 to 2028) in padframe coords:
#   X: 226 + 503.1 = 729.1  to  226 + 2047.5 = 2273.5 um
#   Y: 214 + 507.0 = 721.0  to  214 + 2028.0 = 2242.0 um

CHIP_W_UM   = 3000.0
CHIP_H_UM   = 3000.0
# Core logic bounds in padframe coordinate system (um for LayoutView.zoom_box)
CORE_X0_UM  = 729.0   # um
CORE_Y0_UM  = 721.0   # um
CORE_X1_UM  = 2274.0  # um
CORE_Y1_UM  = 2242.0  # um

print("=" * 60)
print("  Layout Image Export — async_fifo chip")
print("=" * 60)

if not os.path.isfile(CHIP_GDS):
    raise FileNotFoundError(f"Chip GDS not found: {CHIP_GDS}")

print(f"\n[1/3] Loading GDS: {CHIP_GDS}")
lv = pya.LayoutView()
lv.load_layout(CHIP_GDS, True)
lv.max_hier()

# Apply PDK layer colors if available
if os.path.exists(LYP_FILE):
    lv.load_layer_props(LYP_FILE)
    print(f"       Layer properties: {os.path.basename(LYP_FILE)}")
else:
    print(f"       Layer properties: (not found, using defaults)")

# ─── Full chip image (2048px wide) ────────────────────────────────────────────
print(f"\n[2/3] Saving full-chip PNG ({CHIP_W_UM:.0f} x {CHIP_H_UM:.0f} um)...")
IMG_W = 2048
IMG_H = int(IMG_W * CHIP_H_UM / CHIP_W_UM)

lv.zoom_fit()
lv.save_image(OUT_CHIP, IMG_W, IMG_H)
print(f"       Saved: {OUT_CHIP}  ({IMG_W} x {IMG_H} px)")

# ─── Core zoom image (1600px square) ──────────────────────────────────────────
print(f"\n[3/3] Saving core-zoom PNG (core logic region in padframe)...")
core_box = pya.DBox(CORE_X0_UM, CORE_Y0_UM, CORE_X1_UM, CORE_Y1_UM)
lv.zoom_box(core_box)
lv.save_image(OUT_CORE, 1600, 1600)
print(f"       Saved: {OUT_CORE}  (1600 x 1600 px)")

print(f"\n{'=' * 60}")
print(f"  [SUCCESS] Layout images saved")
print(f"  Full chip : {OUT_CHIP}")
print(f"  Core zoom : {OUT_CORE}")
print(f"{'=' * 60}")
