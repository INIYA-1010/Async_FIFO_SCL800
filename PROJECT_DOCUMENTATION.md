# Asynchronous Dual-Clock FIFO (`100 MHz / 66.67 MHz`) — Complete Project Documentation

**Project Directory**: `/labroot/OpenLane/Asyn_FIFO`  
**Design Top Module**: `async_fifo` (Core) / `async_fifo_chip` (Full-Chip with `frame3mmx3mm` PadFrame)  
**Target Clock Frequencies**: `WCLK = 100.00 MHz (10.00 ns)`, `RCLK = 66.67 MHz (15.00 ns)`  
**Technology / PDK**: Semi-Conductor Laboratory (SCL) `800 nm` (`0.8 µm`) CMOS (`scl_cp8d`, `5.0 V`, 2-metal interconnect: `metal1` H / `metal2` V)

---

## 1. Executive Project Summary

This standalone project implements a **`16 × 8` (`DATA_WIDTH = 8`, `ADDR_WIDTH = 4`) Asynchronous Dual-Clock FIFO** taken cleanly from **RTL to tapeout-ready GDSII** using OpenLane's underlying open-source ASIC engines (`Yosys`, `OpenROAD` / `OpenRCX` / `OpenSTA`, `KLayout`, and `Icarus Verilog`) in a transparent, stage-by-stage manual flow.

### Key Signoff Achievements
- **Timing Closure (`10.00 ns / 15.00 ns` + Full I/O SDC)**: Setup `WNS = 0.0000 ns`, `TNS = 0.0000 ns`; Hold `WNS = 0.0000 ns`, `TNS = 0.0000 ns` (`+0.0016 ns` tightest `WCLK` reg, `+0.0171 ns` tightest `RCLK` output `rdata[4]`).
- **Design Rule Checks (Electrical DRVs)**: `0` `max_capacitance`, `0` `max_slew`, and `0` `max_fanout` violations (`+0.0019 pF` cap margin, `0.7616 / 1.5000 ns` slew, `4 / 4` max fanout).
- **Physical Verification (KLayout DRC & LVS)**:
  - **Core DRC (`async_fifo.gds`)**: **`0`** violations across all `71` SCL `cp8d` rules.
  - **Full-Chip DRC (`async_fifo_chip.gds`)**: **`0`** violations across all `71` SCL `cp8d` rules.
  - **Core & Full-Chip LVS**: **`INFO : Congratulations! Netlists match.`**
- **CDC & Reset Integrity**: `0` clock-domain leaks, `0` inverted clock sinks (`187` `WCLK` FFs, `47` `RCLK` FFs), `0` wrong-domain/polarity async reset sinks (`59` `wrst_n`, `47` `rrst_n`), `6.9044 ns` max Gray-pointer CDC flight arrival (`< 10.00 ns`).
- **Functional & SDF Verification**: RTL and post-layout SDF-annotated simulations pass `48 / 48` writes/reads (`0` errors) and dual-clock phase-shifted stress + mid-flight reset tests (`SDF_STRESS_PASS: wr_postrst=1 rd_postrst=1 errors=0`).

---

## 2. Technology & PDK Specifications

| Parameter | Value / Specification | Source File |
| :--- | :--- | :--- |
| **Foundry Process** | SCL `800 nm` (`0.8 µm`) CMOS (`SCL_CP8D_PDK_v1`, `L = 8e-7 m`) | [core_iolib_cp8d.cdl](file:///labroot/OpenLane/Asyn_FIFO/9_gds_cdl/core_iolib_cp8d.cdl) |
| **Standard-Cell Liberty** | `cp8d_core_typ` (`nom_voltage : 5` V, table lookup) | [cp8d_core_typ.lib](file:///labroot/OpenLane/Asyn_FIFO/config/cp8d_core_typ.lib) |
| **Manufacturing Grid** | `0.005 µm` (`1000` DBU/µm) | [tech_cp8d.lef](file:///home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks/scl_cp8d/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef) |
| **Routing Layers** | `metal1` (Horizontal, width `1.7 µm`, pitch `3.7 µm`, spacing `1.2 µm`)<br>`metal2` (Vertical, width `2.0 µm`, pitch `3.9 µm`, spacing `1.4 µm`) | `tech_cp8d.lef` |
| **Via Rules (`M2_M1`)** | `1.5 × 1.5 µm` via (`>= 0.5 µm` M1/M2 enclosure, `>= 1.0 µm` via-to-poly spacing) | `tech_cp8d.lef`, `cp8d_drc.drc` |
| **Placement Site / Rows** | `CORE` (`3.9 × 25.35 µm`), alternating rows removed → `50.7 µm` row pitch | [floorplan_cp8d.tcl](file:///labroot/OpenLane/Asyn_FIFO/config/floorplan_cp8d.tcl) |
| **Core Die / Active Rows** | Die `2548.0 × 2572.0 µm` (`43` rows × `550` sites = `202.8..2347.8 × 202.8..2357.55 µm`) | `floorplan_cp8d.tcl` |
| **PadFrame (`frame3mmx3mm`)** | `3000.0 × 3000.0 µm` (`12 ASPAD00 + 12 SPAD00 + 2 PVDD01 + 2 PVSS01 + OS0064`) | [async_fifo_chip.cdl](file:///labroot/OpenLane/Asyn_FIFO/9_gds_cdl/async_fifo_chip.cdl) |
| **Calibrated RCX Model** | `scl800_cal.rcx.lib` | [scl800_cal.rcx.lib](file:///labroot/OpenLane/Asyn_FIFO/config/scl800_cal.rcx.lib) |

---

## 3. RTL Architecture & Timing Optimization Strategy

The design follows Clifford E. Cummings' dual-clock asynchronous FIFO architecture in [1_rtl/async_fifo.v](file:///labroot/OpenLane/Asyn_FIFO/1_rtl/async_fifo.v), preserving exact top-level pin compatibility while breaking critical SCL `0.8 µm` combinational chains:

### 3.1 Top-Level Port Interface (`async_fifo`)

| Domain | Port | Direction | Width | Role |
| :--- | :--- | :---: | :---: | :--- |
| **Write** | `wclk` | Input | `1` | Write clock (`100.00 MHz`, `10.00 ns`) |
| **Write** | `wrst_n` | Input | `1` | Active-low asynchronous write reset |
| **Write** | `winc` | Input | `1` | Write enable request |
| **Write** | `wdata` | Input | `8` | Write data bus `[7:0]` |
| **Write** | `wfull` | Output | `1` | FIFO full flag (registered in `WCLK`) |
| **Read** | `rclk` | Input | `1` | Read clock (`66.67 MHz`, `15.00 ns`) |
| **Read** | `rrst_n` | Input | `1` | Active-low asynchronous read reset |
| **Read** | `rinc` | Input | `1` | Read pointer increment enable |
| **Read** | `rdata` | Output | `8` | Read data output `[7:0]` (FWFT combinational mux from `raddr_b0..b3`) |
| **Read** | `rempty` | Output | `1` | FIFO empty flag (registered in `RCLK`) |

### 3.2 Key RTL & Physical Optimizations
1. **Speculative `+1` Pointer Pre-Registration (`wptr_full`, `rptr_empty`)**:
   - Registers `wbin_p1` / `wptr_p1` and `rbin_p1` / `rptr_p1` alongside `wbin` / `wptr` and `rbin` / `rptr`, computing `wgray_p2` / `rgray_p2` via explicit parallel carry-lookahead logic.
   - Computes `wfull_no_inc` and `wfull_on_inc` (`rempty_no_inc` and `rempty_on_inc`) in parallel and selects the final next-state flag via `w_en = winc & ~wfull_ctrl` (`r_en = rinc & ~rempty_ctrl`), decoupling `winc`/`wfull` from the serial binary+Gray carry chain.
2. **One-Hot Write Decode & Bank Replication (`wptr_full`, `fifo_mem`)**:
   - Replaces 4-to-16 binary decode inside the write-clock cycle with a registered rotating 16-bit one-hot vector `waddr_1hot[15:0]` and replicated `wfull_mem[15:0]`, paired with nibble-split enables `we_lo[15:0]` (`[3:0]`) and `we_hi[15:0]` (`[7:4]`).
   - Allows `mem[0:15]` storage FFs to map to faster non-reset `DFFL11` cells (`~1.4 ns` faster `C→Q` than `DFCL11`), while keeping async resets strictly on control/pointer/sync FFs (`DFCL11` / `DFPR11`).
3. **4× Read-Address Replication (`raddr_b0..b3`)**:
   - Replicates the 4-bit read address across 4 kept (`(* keep = 1 *)`) register banks (`raddr_b0`→`rdata[1:0]`, ..., `raddr_b3`→`rdata[7:6]`), cutting read-mux fanout by `4×`.
4. **CTS Leaf Balancing & DRV Repeater Cloning ([cts_cp8d.tcl](file:///labroot/OpenLane/Asyn_FIFO/config/cts_cp8d.tcl))**:
   - Rebalances `WCLK` (`187` sinks, `0.4328 ns` setup skew) and `RCLK` (`47` sinks, `0.3496 ns` setup skew), swaps critical `sync_r2w` stage-2 capture bits onto matched clock leaves, and clones overloaded `fifo_mem_inst` decode gates across `opt_drv_*_s2n_*` repeater buffers.
5. **Post-Route `9.4.1` Via-to-Poly Cleanup ([fix_via_poly_drc.py](file:///labroot/OpenLane/Asyn_FIFO/config/fix_via_poly_drc.py))**:
   - Resolves OpenROAD `detailed_route`'s lack of LEF `via`-to-`poly` `1.0 µm` spacing rules by shifting 4 `M2_M1` vias onto poly-free `M1` segments and eliminating 3 redundant pin vias via direct `M1` connections into `NOR201`/`NND201` cell pins.

---

## 4. Complete Directory & File Reference (`/labroot/OpenLane/Asyn_FIFO`)

```text
/labroot/OpenLane/Asyn_FIFO/
├── run_openlane.sh                    # Complete 13-stage automation & manual-step runner
├── PROJECT_DOCUMENTATION.md           # This complete project handbook
├── FINAL_OPTIMIZATION_REPORT.md       # Baseline vs. optimized signoff comparison
├── PPA_REPORT.md                      # Complete Power, Performance & Area analysis
├── 1_rtl/
│   └── async_fifo.v                   # Optimized dual-clock FIFO RTL (5 modules)
├── 2_tb/
│   ├── tb_async_fifo_postlay.v        # 48 R/W SDF-annotated post-layout functional testbench
│   ├── tb_sdf_stress.v                # Phase-offset, boundary & mid-flight reset SDF stress TB
│   ├── rtl_stress_tb.v                # Exhaustive RTL randomized dual-clock stress testbench
│   ├── filler_stubs.v                 # Verilog stub modules for FILLER1..6 cells
│   ├── opt_tb.log, opt_stress.log     # Pre-layout RTL verification logs
│   └── sdf_postlay.log, sdf_stress.log# Post-layout SDF simulation logs
├── 3_synthesis/
│   ├── async_fifo_sys.v               # Yosys synthesized gate-level netlist (862 cells)
│   └── yosys.log                      # Synthesis stdout log
├── 4_floorplan/
│   ├── async_fifo.def                 # Initial floorplan DEF (43 rows × 550 sites + pins)
│   ├── async_fifo_pdn.def             # Floorplan DEF with 10 um PDN rings & 7 um followpins
│   └── floorplan.log, pdn.log         # Floorplan & PDN execution logs
├── 5_placement/
│   ├── async_fifo_pl.def              # Timing-driven detailed-placed DEF
│   ├── async_fifo_plcts.odb           # OpenDB snapshot passed into CTS
│   └── placement.log                  # Global + detailed placement log
├── 6_cts/
│   ├── async_fifo_plcts.def           # Post-CTS, DRV-repaired & timing-closed DEF
│   ├── async_fifo_plcts.odb           # Post-CTS OpenDB database
│   └── cts.log                        # CTS + optimization diagnostic log
├── 7_routing/
│   ├── async_fifo_rt.def              # Final routed + 9.4.1-fixed core DEF
│   ├── async_fifo_rt_sim.v            # Routed Verilog netlist (for STA & SDF sim)
│   ├── async_fifo_rt_pwr.v            # Routed power Verilog netlist (for CDL/LVS)
│   ├── drc_detailed.rpt               # OpenROAD detailed-route DRC output
│   └── routing.log                    # Global + detailed route log (DRT-0199 = 0)
├── 8_signoff_timing_spef/
│   ├── async_fifo_rt.spef             # OpenRCX calibrated RC parasitic SPEF
│   ├── async_fifo_rt.sdf              # Back-annotated timing SDF
│   ├── wns_report.txt, tns_report.txt # WNS/TNS max & min summaries (0.0000)
│   ├── clock_skew.txt                 # WCLK & RCLK setup/hold skew report
│   ├── drv_summary.txt, drv_violators.txt # Max slew/cap/fanout reports (0 violators)
│   ├── setup_endpoints_all.rpt        # All 246 RCLK + WCLK setup endpoint slacks
│   ├── hold_endpoints_all.rpt         # All RCLK + WCLK hold endpoint slacks
│   ├── setup_wclk_report.txt          # Top 10 detailed WCLK setup paths
│   ├── setup_rclk_report.txt          # Top 10 detailed RCLK setup paths
│   ├── hold_timing_report.txt         # Top 10 detailed hold paths
│   ├── timing_report.txt              # Min/max full clock-expanded timing report
│   ├── power_report.txt               # Post-route SPEF power report (0.17507 W)
│   ├── cdc_flight_report.txt          # Unconstrained Gray-pointer CDC flight paths
│   ├── cdc_reset_audit.txt            # Clock polarity, reset domain & 2-FF sync audit
│   └── rcx.log, sta.log               # OpenRCX & OpenSTA execution logs
├── 9_gds_cdl/
│   ├── async_fifo.gds                 # Core layout GDSII (1.8 MB)
│   ├── async_fifo_chip.gds            # Full-chip 3×3 mm GDSII with PadFrame + OS0064 (11 MB)
│   ├── async_fifo.cdl                 # Core CDL netlist for LVS (216 KB)
│   ├── async_fifo_chip.cdl            # Full-chip wrapper + core CDL netlist for LVS
│   ├── core_iolib_cp8d.cdl            # Standard-cell SPICE/CDL subckt definitions
│   ├── OS0064.gds                     # Silicon ID logo GDSII (placed at 435.0, 321.5 um)
│   ├── async_fifo_chip.png            # 2048×2048 full-chip layout image
│   ├── async_fifo_core_zoom.png       # 1600×1600 core+ring zoom layout image
│   ├── def2gds.py                     # KLayout batch DEF -> GDSII converter
│   ├── verilog2spice.py               # Verilog power netlist -> CDL converter
│   ├── regenerate_chip_gds.py         # Automated core+padframe assembly & strap router
│   ├── export_layout_image.py         # KLayout batch PNG exporter
│   └── core_gds.log, core_cdl.log, chip_gds.log
├── 10_physical_verification/
│   ├── DRC_REPORT.md                  # Complete 71-rule KLayout DRC analysis report
│   ├── scl_core_drc.txt               # Core KLayout XML DRC database (0 items)
│   ├── scl_chip_drc.txt               # Full-chip KLayout XML DRC database (0 items)
│   ├── scl_core_lvs.log               # Core LVS log (Congratulations! Netlists match.)
│   ├── scl_chip_lvs.log               # Full-chip LVS log (Congratulations! Netlists match.)
│   ├── async_fifo_extracted.cir       # Core LVS extracted SPICE netlist
│   ├── async_fifo_chip_extracted.cir  # Chip LVS extracted SPICE netlist
│   ├── async_fifo.lvsdb, async_fifo_chip.lvsdb # KLayout LVS databases
│   └── core_drc.log, chip_drc.log
├── config/
│   ├── async_fifo.sdc                 # 10/15 ns clocks, uncertainty 0.20/0.30, full I/O delays
│   ├── cp8d_core_typ.lib              # Core Liberty timing & power library
│   ├── scl800_cal.rcx.lib             # Calibrated OpenRCX extraction rules
│   ├── yosys_script.tcl               # Stage 1 synthesis script (-D 5500 ps)
│   ├── floorplan_cp8d.tcl             # Stage 2 floorplan & I/O pin placement
│   ├── pdn_cp8d.tcl                   # Stage 3 power grid & ring generation
│   ├── placement_cp8d.tcl             # Stage 4 timing-driven & routability placement
│   ├── cts_cp8d.tcl                   # Stage 5 CTS, skew balance & DRV/setup repair
│   ├── routing_cp8d.tcl               # Stage 6 global & detailed routing
│   ├── fix_via_poly_drc.py            # Stage 6 post-route 9.4.1 via-to-poly DRC fixer
│   ├── rcx_cp8d.tcl                   # Stage 7 OpenRCX SPEF extraction
│   └── run_sta.tcl                    # Stage 8 OpenSTA signoff reports & SDF export
└── logs/
    ├── openlane_full_run.log          # Master run_openlane.sh log
    └── stage1_synth.log .. stage5_cts.log # Stage execution logs
```

---

## 5. Complete Commands & Execution Instructions

### 5.1 Environment Setup (Required Only for Raw CLI Commands)
`run_openlane.sh` sets these automatically. If invoking `openroad` or `klayout` manually in a fresh shell, run:
```bash
cd /labroot/OpenLane/Asyn_FIFO
export HOME=/home/echiphub
export MY_DTECH_DIR_PATH="/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d"
export PDK_ROOT="$MY_DTECH_DIR_PATH/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks"
export PDK="scl_cp8d"
export KLAYOUT_PATH="$PDK_ROOT/$PDK/libs.tech/klayout"
```

### 5.2 Automated Flow Runner (`run_openlane.sh`)
```bash
cd /labroot/OpenLane/Asyn_FIFO
./run_openlane.sh --help            # Show CLI options and all 13 stages
./run_openlane.sh                   # Run complete RTL-to-GDS + DRC/LVS + SDF flow (Stages 1–13)
./run_openlane.sh --from 5          # Resume flow starting at Stage 5 (CTS)
./run_openlane.sh --only 8          # Run a single stage (e.g., Stage 8 Signoff STA)
./run_openlane.sh --gui             # Run full flow and open async_fifo_chip.gds in KLayout GUI
./run_openlane.sh --from 14 --gui   # Open existing async_fifo_chip.gds in KLayout GUI without re-running stages
```

### 5.3 Manual Stage-by-Stage Commands (All 13 Stages)

| Stage | Description | Automated Option | Exact Raw Tool Command (from `/labroot/OpenLane/Asyn_FIFO`) |
| :---: | :--- | :--- | :--- |
| **1** | RTL Synthesis (`-D 5500`) | `./run_openlane.sh --only 1` | `yosys -c config/yosys_script.tcl` |
| **2** | Floorplan & Pin Placement | `./run_openlane.sh --only 2` | `openroad -exit config/floorplan_cp8d.tcl` |
| **3** | Power Distribution Network | `./run_openlane.sh --only 3` | `openroad -exit config/pdn_cp8d.tcl` |
| **4** | Timing-Driven Placement | `./run_openlane.sh --only 4` | `openroad -exit config/placement_cp8d.tcl` |
| **5** | CTS + DRV/Setup Closure | `./run_openlane.sh --only 5` | `openroad -exit config/cts_cp8d.tcl` |
| **6** | Route + `9.4.1` Via Fix | `./run_openlane.sh --only 6` | `openroad -exit config/routing_cp8d.tcl && python3 config/fix_via_poly_drc.py 7_routing/async_fifo_rt.def` |
| **7** | SPEF Parasitic Extraction | `./run_openlane.sh --only 7` | `openroad -exit config/rcx_cp8d.tcl` |
| **8** | Signoff STA & SDF Export | `./run_openlane.sh --only 8` | `openroad -exit config/run_sta.tcl` |
| **9** | Core DEF → GDS & Core CDL | `./run_openlane.sh --only 9` | `klayout -b -zz -rd in_def=7_routing/async_fifo_rt.def -rd out_gds=9_gds_cdl/async_fifo.gds -rd tech_lef="$PDK_ROOT/$PDK/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef" -rd cell_lefs="$PDK_ROOT/$PDK/libs.ref/digital_cp8d/lef/core_cp8d.lef,$PDK_ROOT/$PDK/libs.ref/digital_cp8d/lef/corner_cp8d.lef,$PDK_ROOT/$PDK/libs.ref/digital_cp8d/lef/pads_cp8d.lef" -rd in_gds="$PDK_ROOT/$PDK/libs.ref/digital_cp8d/gds/std_cells_cp8d.gds,$PDK_ROOT/$PDK/libs.ref/digital_cp8d/gds/pads_cp8d.gds,$PDK_ROOT/$PDK/libs.ref/digital_cp8d/gds/CORNER.gds" -rd layer_map="$PDK_ROOT/$PDK/libs.tech/klayout/tech/scl_cp8d.map" -r 9_gds_cdl/def2gds.py` <br>`python3 9_gds_cdl/verilog2spice.py -spice 9_gds_cdl/core_iolib_cp8d.cdl -verilog 7_routing/async_fifo_rt_pwr.v -output 9_gds_cdl/async_fifo.cdl -pos_pwr VDD -neg_pwr GROUND` |
| **10** | Full-Chip GDS Assembly | `./run_openlane.sh --only 10` | `klayout -b -zz -r 9_gds_cdl/regenerate_chip_gds.py` |
| **11** | Core & Chip DRC + LVS | `./run_openlane.sh --only 11` | `klayout -b -zz -rd input=9_gds_cdl/async_fifo.gds -rd top_cell=async_fifo -rd report1=10_physical_verification/scl_core_drc.txt -r "$PDK_ROOT/$PDK/libs.tech/klayout/tech/drc/cp8d_drc.drc"` (and similarly for `async_fifo_chip.gds`, plus LVS via `lvs_os_scl_cp8d.lvs`) |
| **12** | SDF Post-Layout & Stress Sims | `./run_openlane.sh --only 12` | `iverilog -g2005 -gspecify -Ttyp -o 2_tb/sim_sdf.vvp "$PDK_ROOT/$PDK/libs.ref/digital_cp8d/verilog/cp8d.v" 2_tb/filler_stubs.v 7_routing/async_fifo_rt_sim.v 2_tb/tb_async_fifo_postlay.v && vvp 2_tb/sim_sdf.vvp` |
| **13** | Layout PNG Export | `./run_openlane.sh --only 13` | `klayout -b -zz -r 9_gds_cdl/export_layout_image.py` |

### 5.4 Opening the Final GDS Layout in KLayout GUI
```bash
# Recommended (sets PDK_ROOT/PDK in current shell & applies SCL layer colors):
export PDK_ROOT="/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks"
export PDK="scl_cp8d"
klayout -e -l "$PDK_ROOT/$PDK/libs.tech/klayout/tech/scl_cp8d.lyp" 9_gds_cdl/async_fifo_chip.gds

# Read-only viewer mode (prevents accidental shape edits during live demo):
klayout -l "$PDK_ROOT/$PDK/libs.tech/klayout/tech/scl_cp8d.lyp" 9_gds_cdl/async_fifo_chip.gds
```

### 5.5 Running RTL Functional Stress Verification
```bash
cd /labroot/OpenLane/Asyn_FIFO
iverilog -g2005 -o 2_tb/rtl_stress.vvp 1_rtl/async_fifo.v 2_tb/rtl_stress_tb.v && vvp 2_tb/rtl_stress.vvp
```

---

## 6. Timing Constraints (`config/async_fifo.sdc`) & PadRing Mapping

### 6.1 SDC Summary
- `WCLK`: `10.00 ns` (`100.00 MHz`), `RCLK`: `15.00 ns` (`66.67 MHz`), `set_clock_groups -asynchronous`
- `set_propagated_clock [all_clocks]`
- Clock uncertainty: `setup = 0.20 ns`, `hold = 0.30 ns` on both clocks
- Inputs (`winc`, `wdata[*]`, `rinc`, `wrst_n`, `rrst_n`): `transition = 0.50 ns`, `input_delay max = 2.00 ns`, `min = 0.20 ns`
- Outputs (`wfull`, `rempty`, `rdata[*]`): `load = 0.12 pF`, `output_delay max = 2.00 ns`, `min = 0.00 ns`

### 6.2 PadFrame Signal & Power Mapping (`frame3mmx3mm` + `regenerate_chip_gds.py`)
- **West Pads (Core Left)**: `wdata[3]`, `wdata[1]`, `wdata[6]`, `wdata[7]`, `wdata[2]` (plus `VDD` strap at `y = 1070..1080 µm` and `GROUND` strap at `y = 1846..1856 µm`)
- **South Pads (Core Bottom)**: `wdata[0]`, `winc`, `wrst_n`, `rempty` (center), `rrst_n`, `rinc`, `rdata[0]`
- **East Pads (Core Right)**: `rclk`, `rdata[3]`, `rdata[7]`, `rdata[4]`, `rdata[1]` (plus `GROUND` strap at `y = 1130..1138 µm` and `VDD` strap at `y = 1833..1843 µm`)
- **North Pads (Core Top)**: `wclk`, `wdata[5]`, `wdata[4]`, `wfull` (center), `rdata[5]`, `rdata[6]`, `rdata[2]`
- **Silicon ID (`OS0064`)**: Placed at `(435.0, 321.5)` µm in the bottom-left cavity with `>= 4.8 µm` clearance above South I/O routes (`y = 309, 314, 319 µm`).

---

## 7. Complete Verification & PPA Summary

| Verification Category | Metric / Check | Result | Report Reference |
| :--- | :--- | :--- | :--- |
| **Synthesis (Yosys)** | Mapped cell count / area | `862` cells (`2610.60` units) | [stage1_synth.log](file:///labroot/OpenLane/Asyn_FIFO/logs/stage1_synth.log) |
| **Detailed Route (`DRT-0199`)** | Post-route violations | **`0` violations** (`548,655.84 µm` wirelength, `5,310` vias) | [routing.log](file:///labroot/OpenLane/Asyn_FIFO/7_routing/routing.log) |
| **Setup STA (`max`)** | Overall WNS / TNS | **`0.0000 ns` / `0.0000 ns`** (`WCLK +0.0016 ns`, `RCLK rdata[4] +0.0171 ns`) | [wns_report.txt](file:///labroot/OpenLane/Asyn_FIFO/8_signoff_timing_spef/wns_report.txt), [setup_endpoints_all.rpt](file:///labroot/OpenLane/Asyn_FIFO/8_signoff_timing_spef/setup_endpoints_all.rpt) |
| **Hold STA (`min`)** | Overall WNS / TNS | **`0.0000 ns` / `0.0000 ns`** (`WCLK +0.6936 ns`, `RCLK +0.8357 ns`) | [hold_endpoints_all.rpt](file:///labroot/OpenLane/Asyn_FIFO/8_signoff_timing_spef/hold_endpoints_all.rpt) |
| **Clock Skew** | Setup / Hold skew | `WCLK`: `0.4328 / -0.6036 ns`; `RCLK`: `0.3496 / -0.4515 ns` | [clock_skew.txt](file:///labroot/OpenLane/Asyn_FIFO/8_signoff_timing_spef/clock_skew.txt) |
| **Electrical DRVs** | Slew / Cap / Fanout violators | **`0 / 0 / 0`** (`+0.7384 ns` slew, `+0.0019 pF` cap, `4/4` fanout) | [drv_violators.txt](file:///labroot/OpenLane/Asyn_FIFO/8_signoff_timing_spef/drv_violators.txt), [drv_summary.txt](file:///labroot/OpenLane/Asyn_FIFO/8_signoff_timing_spef/drv_summary.txt) |
| **Power (OpenSTA SPEF)** | Vectorless default power | **`175.07 mW`** (`82.31 mW` seq, `62.96 mW` comb, `29.81 mW` clk, `223.90 nW` leak) | [power_report.txt](file:///labroot/OpenLane/Asyn_FIFO/8_signoff_timing_spef/power_report.txt) |
| **Area (LEF physical)** | Active / Filled Row / Die | `1,016,035.61 µm²` (`1,376` active) / `2,338,157.25 µm²` (`3,799` total) / `6,553,456 µm²` | [PPA_REPORT.md](file:///labroot/OpenLane/Asyn_FIFO/PPA_REPORT.md) |
| **CDC & Reset Audit** | Domain/polarity/flight checks | `0` leaks/inversions; max Gray flight `6.9044 ns` | [cdc_reset_audit.txt](file:///labroot/OpenLane/Asyn_FIFO/8_signoff_timing_spef/cdc_reset_audit.txt) |
| **KLayout DRC** | Core & Full-Chip (`71` rules) | **`0` / `0` violations** | [DRC_REPORT.md](file:///labroot/OpenLane/Asyn_FIFO/10_physical_verification/DRC_REPORT.md) |
| **KLayout LVS** | Core & Full-Chip | **`INFO : Congratulations! Netlists match.`** | [scl_core_lvs.log](file:///labroot/OpenLane/Asyn_FIFO/10_physical_verification/scl_core_lvs.log), [scl_chip_lvs.log](file:///labroot/OpenLane/Asyn_FIFO/10_physical_verification/scl_chip_lvs.log) |
| **SDF Gate Simulations** | Functional & stress tests | `48/48` (`Total Errors : 0`), `SDF_STRESS_PASS: wr_postrst=1 rd_postrst=1 errors=0` | [sdf_postlay.log](file:///labroot/OpenLane/Asyn_FIFO/2_tb/sdf_postlay.log), [sdf_stress.log](file:///labroot/OpenLane/Asyn_FIFO/2_tb/sdf_stress.log) |

---

## 8. Engineering Limitations & Tapeout Considerations

1. **Single-Corner Typical Signoff**: Signoff STA uses typical corner `cp8d_core_typ.lib` (`5.0 V`). Because worst `WCLK` (`+1.6 ps`) and `rdata[4]` (`+17.1 ps`) margins are tight, slow-corner (`TTLWORST` / `WNWP`) STA is recommended prior to foundry tapeout.
2. **PDN IR-Drop Modeling**: OpenROAD `analyze_power_grid` exits with `PSM-0021` because `tech_cp8d.lef` omits via resistance values (`PSM-0040` confirmed 100% power-grid connectivity). Foundry EM/IR verification or adding internal `metal2` power straps is advisable for `175.07 mW` operation before fabrication.
3. **Simulator SDF Annotation Scope**: Icarus Verilog 11.0 emits `WARNING: ... $sdf_annotate currently only uses the first two argument.`, meaning cell `IOPATH` delays are annotated while full `INTERCONNECT` and `SETUPHOLD` timing checks should be re-run in a full-SDF commercial simulator before tapeout.
4. **Why GDSII Appears Only at Stage 9**: Stages `2–6` operate in lightweight **LEF + DEF/ODB** representations (`floorplan`, `pdn`, `placement`, `cts`, `routing`). Full mask-layer GDSII (`async_fifo.gds` → `async_fifo_chip.gds`) is streamed out only after routing completes.
