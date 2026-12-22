# Complete PPA Report (Power, Performance, Area) — `async_fifo` (SCL 0.8µm CP8D)

**Target Specification**: `WCLK = 10.00 ns (100.00 MHz)`, `RCLK = 15.00 ns (66.67 MHz)`  
**Scope**: Compares untouched Baseline (`/labroot/OpenLane/async_fifo_scl800/`) against Optimized Signoff (`/labroot/OpenLane/Asyn_FIFO/`).  
**Sources**: Calibrated post-route RC parasitics (`async_fifo_rt.spef`), routed gate-level netlists (`async_fifo_rt_sim.v`), OpenSTA/OpenROAD `report_power` / timing / DRV / area reports, `core_cp8d.lef` macro dimensions, and routed `async_fifo_rt.def`.

---

## 1. Executive PPA Scorecard

| Pillar | Metric | Baseline (Original `24.50/33.25 ns`) | Baseline @ Target (`10.00/15.00 ns`) | Optimized (`10.00/15.00 ns`) | Delta (vs. Target Baseline / vs. Orig) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Performance** | `WCLK` / `RCLK` Target | `24.50 ns` (`40.82 MHz`) / `33.25 ns` (`30.08 MHz`) | `10.00 ns` (`100 MHz`) / `15.00 ns` (`66.67 MHz`) | **`10.00 ns` (`100 MHz`) / `15.00 ns` (`66.67 MHz`)** | **`2.45×` / `2.22×`** faster closed clock |
| **Performance** | Setup WNS / TNS (`max`) | `0.0000 ns` / `0.0000 ns` (`Fmax ~61.85 / 66.01 MHz`) | **`-6.1670 ns` / `-193.5573 ns`** (`128/158` fail) | **`0.0000 ns` / `0.0000 ns`** (`0` fail) | **`+6.1670 ns` WNS / `+193.5573 ns` TNS** |
| **Performance** | Hold WNS / TNS (`min`) | `0.0000 ns` / `0.0000 ns` | `0.0000 ns` / `0.0000 ns` | **`0.0000 ns` / `0.0000 ns`** (`+0.8357 ns` worst RCLK) | Clean hold closure |
| **Performance** | DRV (`max_cap` / `max_slew` / `max_fo`) | `24` cap (`-0.1275 pF`) / `0` / `0` | `24` cap (`-0.1275 pF`) / `0` / `0` | **`0` / `0` / `0`** (`+0.0019 pF` worst cap) | **100% DRV closure** |
| **Power** | Total Power (OpenSTA SPEF, vectorless) | `88.68 mW` (`0.08868 W`) | `215.89 mW` (`0.21589 W`, same I/O SDC) | **`175.07 mW` (`0.17507 W`)** | **`-18.91%`** iso-freq / `+97.42%` vs `40.8/30.1 MHz` |
| **Area** | Core Active Logic Area (non-filler LEF) | `683,948.07 µm²` (`801` active cells) | `683,948.07 µm²` (`801` active cells) | **`1,016,035.61 µm²` (`1,376` active cells)** | **`+48.55%`** active stdcell area |
| **Area** | Core Filled Row Area (`report_design_area`) | `1,174,516.20 µm²` (`2,051` total cells) | `1,174,516.20 µm²` (`2,051` total cells) | **`2,338,157.25 µm²` (`3,799` total cells)** | **`+99.07%`** core row footprint |
| **Area** | Die / Full-Chip Footprint | `2548 × 2572 µm` / `3000 × 3000 µm` | `2548 × 2572 µm` / `3000 × 3000 µm` | **`2548 × 2572 µm` / `3000 × 3000 µm`** | **`0%` die/chip area growth** |

---

## 2. Performance Breakdown (Post-Route SPEF STA)

| Timing Metric | Baseline @ Target (`10/15 ns`, no I/O SDC) | Optimized (`Asyn_FIFO/config/async_fifo.sdc`) | Notes |
| :--- | :--- | :--- | :--- |
| **`WCLK` Period / Frequency** | `10.00 ns` (`100.00 MHz`) — **FAIL** | **`10.00 ns` (`100.00 MHz`) — PASS** | Setup uncertainty `0.20 ns`, hold `0.30 ns` |
| **`RCLK` Period / Frequency** | `15.00 ns` (`66.67 MHz`) — **FAIL** | **`15.00 ns` (`66.67 MHz`) — PASS** | Propagated clocks across full CTS |
| **Worst `WCLK` Reg Setup Slack** | `-6.1670 ns` (`wptr_full_inst/_57_/D`) | **`+0.0016 ns` (MET)** (`wptr_full_inst/_234_/D`) | RTL restructuring + leaf balancing + bank replication |
| **Worst `RCLK` Reg Setup Slack** | `-0.1498 ns` (`rptr_empty_inst/_74_/D`) | **`+4.2313 ns` (MET)** (`rptr_empty_inst/_171_/D`) | — |
| **I/O Setup Slacks (`2.00 ns` delay, `0.12 pF` load)** | Unconstrained in baseline SDC | `wfull`: **`+1.1218 ns`**, `rempty`: **`+7.0603 ns`**, `rdata[4]` (worst): **`+0.0171 ns`** | Full I/O timing closed inside `Asyn_FIFO` |
| **`WCLK` Setup / Hold Skew** | `0.7630 ns` / `-0.6091 ns` | **`0.4328 ns` / `-0.6036 ns`** | `-0.3302 ns` setup skew reduction on `WCLK` |
| **`RCLK` Setup / Hold Skew** | `0.3355 ns` / `-0.4359 ns` | **`0.3496 ns` / `-0.4515 ns`** | Balanced across 47 RCLK FFs |
| **Max Slew (limit `1.5000 ns`)** | `0.8994 ns` (`+0.6006 ns` MET) | **`0.7616 ns` (`+0.7384 ns` MET)** (`opt_drv_60_s1_0/IN1`) | Improved transition margin |
| **Max Cap (pin-specific limits)** | `-0.1275 pF` (`24` VIOLATED) | **`+0.0019 pF` (`0` VIOLATED)** (`0.1439 / 0.1458 pF` on `_225_/Q`) | Resolved via decoder cloning & DRV buffer tree |
| **Max Fanout (limit `4`)** | `4 / 4` (`0` MET) | **`4 / 4` (`0` MET)** (`rptr_empty_inst/_124_/OUT1`) | Clean |
| **CDC Gray-Pointer Flight (`WCLK <-> RCLK`)** | Async false-path group (`10` Stage-1 FFs) | **Max arrival `6.9044 ns`** (`wptr_full_inst/_252_ -> sync_w2r_inst/_13_`) | Safely `< 10.0000 ns` `WCLK` period |

---

## 3. Power Breakdown (OpenSTA `report_power -digits 4` on Post-Route SPEF)

> **Methodology Note**: Measured in OpenSTA using calibrated post-route SPEF parasitics (`async_fifo_rt.spef`) and vectorless default switching activity (`report_power` does not use VCD toggle files; I/O pads are external to the core netlist, so `Pad Power = 0`). Baseline was also re-evaluated under the exact same `Asyn_FIFO/config/async_fifo.sdc` (`10/15 ns`, `0.50 ns` input transition, `0.12 pF` load) for an iso-frequency, iso-constraint comparison.

| Power Component | Baseline @ Orig (`24.50/33.25 ns`) | Baseline @ Target (`10/15 ns`, `target_freq.sdc`) | Baseline @ Target + Opt I/O SDC (`10/15 ns`) | Optimized @ Target (`10/15 ns`, Opt SDC) | Iso-Freq Delta (Opt vs. Base @ Opt SDC) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Sequential Power** | `41.60 mW` (`46.9%`) | `100.25 mW` (`47.7%`) | `101.05 mW` (`46.8%`) | **`82.31 mW` (`47.0%`)** | **`-18.55%`** |
| **Combinational Power** | `40.13 mW` (`45.3%`) | `92.97 mW` (`44.2%`) | `97.93 mW` (`45.4%`) | **`62.96 mW` (`36.0%`)** | **`-35.71%`** |
| **Clock Network Power** | `6.95 mW` (`7.8%`) | `16.91 mW` (`8.0%`) | `16.91 mW` (`7.8%`) | **`29.81 mW` (`17.0%`)** | **`+76.27%`** |
| **Internal Power (Total)** | `56.44 mW` (`63.6%`) | `134.68 mW` (`64.1%`) | `135.88 mW` (`62.9%`) | **`107.86 mW` (`61.6%`)** | **`-20.62%`** |
| **Switching Power (Total)** | `32.24 mW` (`36.4%`) | `75.45 mW` (`35.9%`) | `80.01 mW` (`37.1%`) | **`67.21 mW` (`38.4%`)** | **`-16.00%`** |
| **Leakage Power (Total)** | `168.06 nW` (`0.0%`) | `168.06 nW` (`0.0%`) | `168.06 nW` (`0.0%`) | **`223.90 nW` (`0.0%`)** | **`+33.23%`** |
| **Total Power** | **`88.68 mW`** | **`210.13 mW`** | **`215.89 mW`** | **`175.07 mW`** | **`-18.91%` (`-40.82 mW`)** |

**Key Power Insights**:
1. **Iso-frequency savings (`-18.91%`, `-40.82 mW`)**: Although total FFs rose from `168` to `234` and CTS buffers from `28` to `49` (raising Clock network power from `16.91 mW` to `29.81 mW`), restructuring logic and eliminating the `24` over-capacitance high-slew combinational nodes cut Combinational power by **`-35.71%`** (`97.93 → 62.96 mW`) and Sequential power by **`-18.55%`** (`101.05 → 82.31 mW`).
2. **Frequency scaling vs. original signoff**: Raising operating frequency **`2.45×` on `WCLK`** (`40.82 → 100.00 MHz`) and **`2.22×` on `RCLK`** (`30.08 → 66.67 MHz`) increased total power by **`+97.42%`** (`88.68 → 175.07 mW`, sub-linear vs. `~2.3–2.4×` clock scaling).

---

## 4. Area & Physical Resource Breakdown (`core_cp8d.lef` + Routed DEF)

| Resource / Area Metric | Baseline (`7_routing/async_fifo_rt.def`) | Optimized (`Asyn_FIFO/7_routing/async_fifo_rt.def`) | Delta |
| :--- | :---: | :---: | :---: |
| **Core Die Size / Area** | `2548.0 × 2572.0 µm` (`6,553,456 µm²`) | `2548.0 × 2572.0 µm` (`6,553,456 µm²`) | `0%` (same die) |
| **Full-Chip PadFrame Area (`async_fifo_chip.gds`)** | `3000.0 × 3000.0 µm` (`9,000,000 µm²`) | `3000.0 × 3000.0 µm` (`9,000,000 µm²`) | `0%` (same package footprint) |
| **Standard-Cell Row Footprint (`report_design_area`)** | `1,174,516.20 µm²` (`30` DEF rows) | **`2,338,157.25 µm²` (`43` DEF rows)** | `+99.07%` |
| **Active Stdcell Area (non-filler LEF `µm²`)** | `683,948.07 µm²` (`801` instances) | **`1,016,035.61 µm²` (`1,376` instances)** | **`+48.55%`** |
| **Sequential Cells (FFs)** | `168` (`289,476.72 µm²`) | **`234` (`433,028.70 µm²`)** | `+66` FFs (`+49.59%` area) |
| **Clock Tree Buffers (`clkbuf_*`, `opt_clk*`)** | `28` (`11,072.88 µm²`) | **`49` (`19,377.54 µm²`)** | `+21` bufs (`+75.00%` area) |
| **DRV / Hold / Opt Buffers (`opt_*`, `drvfix_*`, `inhold_*`)** | `183` (`72,369.18 µm²`) | **`406` (`157,294.22 µm²`)** | `+223` bufs (`+117.35%` area) |
| **Combinational Logic Cells** | `422` (`311,029.29 µm²`) | **`687` (`406,335.15 µm²`)** | `+265` cells (`+30.64%` area) |
| **Filler Cells (`FILLER1..6`)** | `1,250` (`490,568.13 µm²`) | **`2,423` (`1,322,121.65 µm²`)** | `+1,173` fillers |
| **Liberty Abstract Area Units (`cp8d_core_typ.lib`)** | `2,299.42` units | **`3,428.25` units** | `+49.09%` |
| **Routed Wirelength (`M1` + `M2`)** | `312,609.24 µm` (`M1: 135,586.53`, `M2: 177,022.71`) | **`548,655.84 µm`** (`M1: 255,973.80`, `M2: 292,682.04`) | **`+75.51%`** |
| **Routed `M2_M1` Signal Vias** | `3,072` | **`5,310`** | **`+72.85%`** |

---

## 5. Signoff Quality Summary

- **Detailed Route (`DRT-0199`)**: `0` violations (`routing.log`).
- **LVS (KLayout)**: Core (`scl_core_lvs.log`) and Full-Chip (`scl_chip_lvs.log`) both match (`INFO : Congratulations! Netlists match.`).
- **DRC (KLayout)**: **`0` items in `scl_core_drc.txt` and `scl_chip_drc.txt`** (`71 / 71` rules clean after `config/fix_via_poly_drc.py` and full Stages `7–13` re-signoff).
- **CDC / Functional**: `0` clock/reset domain violations (`cdc_reset_audit.txt`); `48/48` writes/reads (`0` errors) and `SDF_STRESS_PASS: wr_postrst=1 rd_postrst=1 errors=0` in Icarus Verilog SDF-annotated simulation (subject to Icarus 11.0 2-argument `$sdf_annotate` warning).
