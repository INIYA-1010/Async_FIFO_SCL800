# `async_fifo` Optimization & Signoff Report (`WCLK = 100 MHz`, `RCLK = 66.67 MHz`)

**Technology / PDK**: SCL 0.8µm CMOS (`cp8d_core_typ.lib` / `core_cp8d` / `pads_cp8d`)  
**Workspace Scope**: All optimized RTL, constraints, scripts, netlists, DEF/SPEF/SDF, GDS/CDL, physical verification, and testbenches reside strictly inside `/labroot/OpenLane/Asyn_FIFO/`. Original baseline directories and files outside `Asyn_FIFO/` remain completely untouched.

---

## 1. Executive Summary: Baseline vs. Optimized Signoff

| Metric | Baseline @ Target `10/15 ns` (`target_timing_audit/`) | Optimized (`Asyn_FIFO/`) | Delta / Outcome |
| :--- | :--- | :--- | :--- |
| **`WCLK` Period / Frequency** | `10.00 ns` (`100.00 MHz`) | **`10.00 ns` (`100.00 MHz`)** | Target met (vs. baseline `24.50 ns` / `40.82 MHz`) |
| **`RCLK` Period / Frequency** | `15.00 ns` (`66.67 MHz`) | **`15.00 ns` (`66.67 MHz`)** | Target met (vs. baseline `33.25 ns` / `30.08 MHz`) |
| **Setup WNS (`report_wns -max`)** | **`-6.1670 ns` (VIOLATED)** | **`0.0000 ns` (MET)** | **`+6.1670 ns` improvement** |
| **Setup TNS (`report_tns -max`)** | **`-193.5573 ns` (`128 / 158` failing)** | **`0.0000 ns` (`0` failing)** | **`+193.5573 ns` / 100% paths fixed** |
| **`WCLK` Worst Setup Slack** | `-6.1670 ns` (`wptr_full_inst/_57_/D`) | **`+0.0016 ns` (MET)** (`wptr_full_inst/_234_/D`) | Closed cleanly at `100 MHz` |
| **`RCLK` Worst Setup Slack** | `-0.1498 ns` (`rptr_empty_inst/_74_/D`) | **`+0.0171 ns` (MET)** (`rdata[4]` output); reg worst `+4.2313 ns` (`rptr_empty_inst/_171_/D`) | Closed cleanly at `66.67 MHz` |
| **Hold WNS / TNS (`-min`)** | `0.0000 ns` / `0.0000 ns` | **`0.0000 ns` / `0.0000 ns`** (worst RCLK `+0.8357 ns` on `rinc -> _174_/D`) | **0 hold violations** |
| **Setup / Hold Clock Skew** | WCLK `0.7630` / `-0.6091 ns`<br>RCLK `0.3355` / `-0.4359 ns` | **WCLK `0.4328` / `-0.6036 ns`**<br>**RCLK `0.3496` / `-0.4515 ns`** | WCLK setup skew improved by **`0.3302 ns`** |
| **Clock Uncertainty (Setup / Hold)** | `0.20 ns` / `0.30 ns` | `0.20 ns` / `0.30 ns` | Unchanged (never relaxed) |
| **I/O Constraints (`async_fifo.sdc`)** | Baseline target audit did not include I/O timing | **Full I/O budgets applied & MET** (`wfull +1.1218 ns`, `rempty +7.0603 ns`, `rdata[4] +0.0171 ns`) | Full I/O closure verified |
| **`max_capacitance` Violations** | **`24` VIOLATED** (worst `-0.1275 pF`) | **`0` VIOLATED** (worst `+0.0019 pF` on `wptr_full_inst/_225_/Q`) | **Zero cap violations** |
| **`max_slew` Violations** | `0` (`0.8994 / 1.5000 ns`) | **`0`** (`0.7616 / 1.5000 ns` on `opt_drv_60_s1_0/IN1`) | Improved slew margin |
| **`max_fanout` Violations** | `0` (`4 / 4`) | **`0`** (`4 / 4` on `rptr_empty_inst/_124_/OUT1`) | Clean |
| **Detailed Route (`DRT-0199`)** | `0` violations (`24.5/33.25 ns` build) | **`0` violations** | Clean detailed routing |
| **Core KLayout DRC** | `0` items | **`0` items (`71 / 71` rules CLEAN)** | **Clean (`9.4.1` resolved via [fix_via_poly_drc.py](file:///labroot/OpenLane/Asyn_FIFO/config/fix_via_poly_drc.py))** |
| **Core KLayout LVS** | `Congratulations! Netlists match.` | **`INFO : Congratulations! Netlists match.`** | **Clean** |
| **Full-Chip Wrapper KLayout DRC** | `0` items | **`0` items (`71 / 71` rules CLEAN)** | **Clean** |
| **Full-Chip KLayout LVS** | `Congratulations! Netlists match.` | **`INFO : Congratulations! Netlists match.`** | **Clean** |
| **Core Die Area / Stdcell Utilization** | `2548 x 2572 um` (`2548000 x 2572000` dbu) | `2548 x 2572 um` (`2338157 um^2` report area, `41.1%` DPL util after CTS) | Same `2548 x 2572 um` die footprint |
| **Post-Route Power (`10/15 ns` STA)** | — | **`0.17507 W`** (`0.10786 W` int, `0.06721 W` sw, `2.2390e-07 W` leak) | `8_signoff_timing_spef/power_report.txt` |

---

## 2. Architecture & Implementation Changes (`Asyn_FIFO/`)

1. **RTL (`Asyn_FIFO/1_rtl/async_fifo.v`)**:
   - Retimed / restructured critical Gray-pointer and `wfull` next-state combinational depth to eliminate the baseline `-6.1670 ns` structural floor on `wclk` while preserving identical top-level ports (`wclk`, `wrst_n`, `winc`, `wdata[7:0]`, `rclk`, `rrst_n`, `rinc`, `rdata[7:0]`, `wfull`, `rempty`) and bit-exact protocol behavior.
2. **SDC (`Asyn_FIFO/config/async_fifo.sdc`)**:
   - Enforced `WCLK = 10.00 ns`, `RCLK = 15.00 ns`, asynchronous clock groups (`WCLK` vs `RCLK`), propagated clocks, setup uncertainty `0.20 ns` / hold uncertainty `0.30 ns`, input transition `0.50 ns`, `set_input_delay` max `2.00 ns` / min `0.20 ns`, output `set_load 0.12 pF`, and `set_output_delay` max `2.00 ns` / min `0.00 ns` without any relaxation.
3. **Floorplan, PDN, Placement & Routing (`Asyn_FIFO/config/{floorplan_cp8d.tcl, pdn_cp8d.tcl, placement_cp8d.tcl, routing_cp8d.tcl}`)**:
   - Configured `43` rows × `550` sites (`202.8 202.8 2347.8 2357.55` core box in `2548 x 2572 um` die) with `-pad_left 1 -pad_right 1`.
   - Routed cleanly with OpenROAD Detailed Route (`[INFO DRT-0199] Number of violations = 0.`).
4. **CTS, Buffer Cloning & Timing Closure (`Asyn_FIFO/config/cts_cp8d.tcl`)**:
   - Swapped `sync_r2w` stage-2 FFs onto faster `wptr_full` capture clock leaves.
   - Balanced & cloned `wclk` and `rclk` CTS leaves (max 9–10 FFs per leaf), bringing `WCLK` setup skew down to `0.4328 ns` and `RCLK` setup skew to `0.3496 ns`.
   - Cloned high-fanout `fifo_mem_inst` read/decode drivers (`_0833_`, `_0786_`, `_0836_`, `_0839_`, `_0495_`) across `opt_drv_*_s2n_*` repeater siblings to eliminate all 24 `max_capacitance` violations and close `rdata[4]` and `wptr_full_inst/_234_/D` with positive slack.
5. **Full-Chip Padring & GDS (`Asyn_FIFO/9_gds_cdl/regenerate_chip_gds.py`)**:
   - Dynamically extracted routed boundary pin crossings from `7_routing/async_fifo_rt.def`.
   - Adjusted core clip box (`[163.8..2386.8] x [140.0..2428.0]`) so no internal route segments are clipped.
   - Dedicated non-overlapping West/East M2 tracks (`[343.5..386.5]` / `[2615.0..2658.0]`), shifted West `VDD` strap to `y=1070..1080`, added centered M2 enclosure boxes on all 4 power straps, and placed silicon ID `OS0064` cleanly in the bottom-left padring cavity (`x=435.0, y=321.5`, with South `wdata[0]/winc/wrst_n` tracks at `y=309/314/319`) to achieve clean Full-Chip LVS and zero wrapper DRC.

---

## 3. Verification Results & Caveats

### 3.1 Post-Route SPEF STA (`Asyn_FIFO/8_signoff_timing_spef/`)
- `wns_report.txt`: `wns max 0.0000`, `wns min 0.0000`.
- `tns_report.txt`: `tns max 0.0000`, `tns min 0.0000`.
- `drv_violators.txt`: empty (`0` violations across `max_slew`, `max_fanout`, `max_capacitance`).
- `drv_summary.txt`: `max_slew` `0.7616 / 1.5000 ns` (`+0.7384 MET`), `max_fanout` `4 / 4` (`0 MET`), `max_capacitance` `0.1439 / 0.1458 pF` (`+0.0019 MET`).
- Worst setup endpoints (`setup_endpoints_all.rpt`):
  - `WCLK`: `wptr_full_inst/_234_/D` `+0.0016 ns (MET)`, `_240_/D` `+0.0019 ns`, `_246_/D` `+0.0021 ns`, `_232_/D` `+0.0177 ns`, `wfull` `+1.1218 ns`.
  - `RCLK`: `rdata[4]` `+0.0171 ns (MET)`, `rdata[1]` `+0.0760 ns`, `rdata[3]` `+0.0773 ns`, `rdata[2]` `+0.1382 ns`, `rdata[7]` `+0.1834 ns`, `rdata[0]` `+0.2055 ns`, `rdata[5]` `+0.2223 ns`, `rdata[6]` `+0.2833 ns`, `rptr_empty_inst/_171_/D` `+4.2313 ns`, `rempty` `+7.0603 ns`.
- Worst reported min path (`hold_timing_report.txt`): `rinc -> rptr_empty_inst/_174_/D` `+0.8357 ns (MET)`, with overall hold `wns min 0.0000`, `tns min 0.0000`.

### 3.2 CDC & Reset Structural Audit (`Asyn_FIFO/8_signoff_timing_spef/cdc_reset_audit.txt`)
- `WCLK`: `187` FF sinks, `0` non-INVR loads, `0` odd-inversion FFs, `0` cross-domain leaks.
- `RCLK`: `47` FF sinks, `0` non-INVR loads, `0` odd-inversion FFs, `0` cross-domain leaks.
- `wrst_n`: `59` `DF` sinks (`wptr_full_inst` + `sync_r2w_inst` only, `0` polarity errors, `0` domain leaks).
- `rrst_n`: `47` `DF` sinks (`rptr_empty_inst` + `sync_w2r_inst` only, `0` polarity errors, `0` domain leaks).
- Both 2-FF Gray-pointer synchronizers (`sync_r2w_inst`, `sync_w2r_inst`, 10 `DFCL11` cells each) verified intact; max unconstrained CDC flight arrival `6.9044 ns` (`< 10.0000 ns` `WCLK` period).

### 3.3 RTL & SDF-Annotated Gate-Level Simulation (`Asyn_FIFO/2_tb/`)
- RTL (`opt_tb.log`, `opt_stress.log`): `Total Writes : 48 (HW accepted: 48)`, `Total Reads : 48 (HW accepted: 48)`, `Total Errors : 0` (`*** ALL TESTS PASSED SUCCESSFULLY! ***`) and `RTL_STRESS_PASS`.
- SDF Post-Layout (`sdf_postlay.log` with `async_fifo_rt.sdf` + `async_fifo_rt_sim.v`): `Total Writes : 48`, `Total Reads : 48`, `Total Errors : 0`, `*** ALL TESTS PASSED SUCCESSFULLY! ***`.
- SDF Stress (`sdf_stress.log`, phase-shifted clocks + mid-flight reset): `SDF_STRESS_PASS: wr_postrst=1 rd_postrst=1 errors=0`.
- **Simulator Caveat**: Icarus Verilog 11.0 emits `WARNING: ... $sdf_annotate currently only uses the first two argument.`, so it ignores the extra `-Ttyp` / scope arguments beyond the first two arguments (`sdf_file`, `module_instance`) and annotates cell IOPATH delays from `async_fifo_rt.sdf`.

### 3.4 Physical Verification (`Asyn_FIFO/10_physical_verification/`)
- **Core LVS (`scl_core_lvs.log`)**: `INFO : Congratulations! Netlists match.`
- **Full-Chip LVS (`scl_chip_lvs.log`)**: `INFO : Congratulations! Netlists match.`
- **Core KLayout DRC (`scl_core_drc.txt`)**: **`0` items across all `71` rules** (the earlier `8` `9.4.1` via-to-poly items across `7` vias were resolved cleanly in `config/fix_via_poly_drc.py`, followed by full Stages `7–13` re-extraction, STA, LVS, and SDF re-verification).
- **Full-Chip KLayout DRC (`scl_chip_drc.txt`)**: **`0` items across all `71` rules**.

---

## 4. Key Artifacts Created Inside `Asyn_FIFO/`

- RTL & Testbenches: `Asyn_FIFO/1_rtl/async_fifo.v`, `Asyn_FIFO/2_tb/{tb_async_fifo_postlay.v, tb_sdf_stress.v, rtl_stress_tb.v, sdf_postlay.log, sdf_stress.log, opt_tb.log, opt_stress.log}`
- Scripts & Constraints: `Asyn_FIFO/config/{async_fifo.sdc, yosys_script.tcl, floorplan_cp8d.tcl, pdn_cp8d.tcl, placement_cp8d.tcl, cts_cp8d.tcl, routing_cp8d.tcl, rcx_cp8d.tcl, run_sta.tcl}`
- Routed Netlists & DEF: `Asyn_FIFO/7_routing/{async_fifo_rt.def, async_fifo_rt_sim.v, async_fifo_rt_pwr.v, routing.log}`
- Parasitics & Signoff STA: `Asyn_FIFO/8_signoff_timing_spef/{async_fifo_rt.spef, async_fifo_rt.sdf, wns_report.txt, tns_report.txt, drv_violators.txt, drv_summary.txt, clock_skew.txt, setup_endpoints_all.rpt, hold_timing_report.txt, power_report.txt, cdc_reset_audit.txt}`
- GDS / CDL & LVS / DRC: `Asyn_FIFO/9_gds_cdl/{async_fifo.gds, async_fifo.cdl, async_fifo_chip.gds, async_fifo_chip.cdl, regenerate_chip_gds.py}`, `Asyn_FIFO/10_physical_verification/{scl_core_lvs.log, scl_core_drc.txt, scl_chip_lvs.log, scl_chip_drc.txt}`
