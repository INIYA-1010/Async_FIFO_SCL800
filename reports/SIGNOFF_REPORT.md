# Asynchronous Dual-Clock FIFO (`OS0064`) — Complete Signoff Report

- **Design / Top Cell**: `async_fifo` (core) / `async_fifo_chip` (full chip)
- **Silicon ID**: `OS0064` (`270.0 × 60.0 µm` at `(350.0, 350.0) µm`)
- **Process / PDK**: SCL `0.8 µm` CP8D (`5.0 V`, `metal1` + `metal2`)
- **Padframe**: `frame3mmx3mm` (`3000.0 × 3000.0 µm`, 24 signal I/O + 2 `PVDD01` + 2 `PVSS01`)
- **Final Chip GDS MD5**: `64d6cfdb4c9d5d214cf071fb25816971` (`async_fifo_chip.gds`, local artifact)

*(Note: Large binary/PDK-derived files such as `.gds`, `.def`, `.cdl`, `.sdf`, `.spef`, `.lvsdb`, and raw DRC databases are excluded from GitHub via [`.gitignore`](../.gitignore). Tracked text reports and logs are linked below.)*

---

## 1. Physical Geometry & Routing Summary

| Metric | Value | Source |
|---|---|---|
| **Full-Chip Die Area** | `3000.0 × 3000.0 µm` (`3 mm × 3 mm`, origin `(0, 0)`) | [`regenerate_chip_gds.py`](../9_gds_cdl/regenerate_chip_gds.py) |
| **Core Die / Placement Area** | `2548.0 × 2572.0 µm` die (`503.1..2047.5` × `507.0..2028.0 µm` core) | [`floorplan_cp8d.tcl`](../config/floorplan_cp8d.tcl) |
| **Synthesized Std Cells** | `590` cells (`168` FFs: `39 DFCL11`, `128 DFFL11`, `1 DFPR11`; `422` comb/buf) | [`yosys_script.tcl`](../config/yosys_script.tcl) |
| **Stage 6 DRT Violations** | `0` | [`drc.rpt`](../7_routing/drc.rpt) |

---

## 2. Signoff Static Timing Analysis (OpenSTA + OpenRCX SPEF)

Asynchronous clock groups (`WCLK` and `RCLK`), propagated CTS clocks, uncertainty `0.20 ns` setup / `0.30 ns` hold ([`async_fifo.sdc`](../config/async_fifo.sdc)):

| Clock Domain | Target Period / Freq | Setup Slack | Hold Slack | Status | Source |
|---|---|---|---|---|---|
| **`WCLK`** | `24.50 ns` (`40.82 MHz`) | **`+8.33 ns`** | **`+2.50 ns`** | **MET** | [`setup_timing_report.txt`](../8_signoff_timing_spef/setup_timing_report.txt), [`hold_timing_report.txt`](../8_signoff_timing_spef/hold_timing_report.txt) |
| **`RCLK`** | `33.25 ns` (`30.08 MHz`) | **`+18.10 ns`** | **`+2.56 ns`** | **MET** | [`setup_timing_report.txt`](../8_signoff_timing_spef/setup_timing_report.txt), [`hold_timing_report.txt`](../8_signoff_timing_spef/hold_timing_report.txt) |
| **Global WNS / TNS** | — | **`0.00 ns`** | **`0.00 ns`** | **CLEAN** | [`wns_report.txt`](../8_signoff_timing_spef/wns_report.txt), [`tns_report.txt`](../8_signoff_timing_spef/tns_report.txt) |

---

## 3. KLayout Physical Verification (DRC & LVS)

| Check | Top Cell | Result | Log / Script |
|---|---|---|---|
| **Core DRC** | `async_fifo` | **`0` violations** (`cp8d_drc.drc`) | [`run_drc.sh`](../10_physical_verification/run_drc.sh) |
| **Chip DRC** | `async_fifo_chip` | **`0` violations** (`cp8d_drc.drc`) | [`run_drc.sh`](../10_physical_verification/run_drc.sh) |
| **Core LVS** | `async_fifo` | **`Congratulations! Netlists match.`** (Deep mode) | [`scl_lvs.log`](../10_physical_verification/scl_lvs.log) |
| **Chip LVS** | `async_fifo_chip` | **`Congratulations! Netlists match.`** (Deep mode) | [`scl_chip_lvs.log`](../10_physical_verification/scl_chip_lvs.log) |

---

## 4. Functional Simulation (`Icarus Verilog`)

- **Pre-Layout RTL Testbench** ([`async_fifo_tb.v`](../2_tb/async_fifo_tb.v)): `wclk = 100 MHz`, `rclk = 66.67 MHz`
  - Test 1 (`Write-to-Full` `16` bytes, `wfull = 1`) + Test 2 (`Read-to-Empty` `16` bytes, `rempty = 1`) + Test 3 (`32` asynchronous concurrent writes/reads)
  - Result: **`Total Writes: 48`, `Total Reads: 48`, `Total Errors: 0` (`ALL TESTS PASSED SUCCESSFULLY!`)**
- **Post-Layout Gate Testbench** ([`tb_async_fifo_postlay.v`](../2_tb/tb_async_fifo_postlay.v)): Verifies routed `async_fifo_rt_sim.v` against SCL gate primitives (`cp8d.v`).
