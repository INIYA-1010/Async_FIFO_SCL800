# Asynchronous Dual-Clock FIFO (`OS0064`) — Reports & Signoff Hub

Central index for all technical, timing, routing, and physical verification reports for **Async FIFO (`OS0064`)**.

---

## Core Project Reports

| Report | Description |
|---|---|
| [**Technical & Architecture Report**](TECHNICAL_REPORT.md) | Theory of dual-clock CDC, Gray-code pointer conversion, 2-FF synchronizers, full/empty detection, physical implementation, and PCB interfacing |
| [**Complete Tape-Out Signoff Report**](SIGNOFF_REPORT.md) | Verified geometry (`3 × 3 mm`), OpenSTA/SPEF timing (`WCLK` `10.00 ns` / `100.00 MHz`, `RCLK` `15.00 ns` / `66.67 MHz`), KLayout DRC/LVS (`0` violations, netlists match), and simulation metrics |

---

## Stage-by-Stage Verification & Signoff Logs

All raw flow scripts remain in their original directories so flow scripts continue working without breaking path assumptions:

- **Pre-Layout & Post-Layout Testbenches**: [`2_tb/async_fifo_tb.v`](../2_tb/async_fifo_tb.v) · [`2_tb/rtl_stress_tb.v`](../2_tb/rtl_stress_tb.v) · [`2_tb/tb_async_fifo_postlay.v`](../2_tb/tb_async_fifo_postlay.v) · [`2_tb/tb_sdf_stress.v`](../2_tb/tb_sdf_stress.v)
- **Detailed Routing DRC**: [`7_routing/drc.rpt`](../7_routing/drc.rpt) (`0` violations)
- **Signoff STA (`OpenSTA` + `OpenRCX`)**:
  - [`wns_report.txt`](../8_signoff_timing_spef/wns_report.txt) · [`tns_report.txt`](../8_signoff_timing_spef/tns_report.txt) (`0.0000 ns`)
  - [`setup_wclk_report.txt`](../8_signoff_timing_spef/setup_wclk_report.txt) (`WCLK +0.0016 ns`) · [`setup_rclk_report.txt`](../8_signoff_timing_spef/setup_rclk_report.txt) (`RCLK +0.0171 ns`)
  - [`hold_timing_report.txt`](../8_signoff_timing_spef/hold_timing_report.txt) (`0` hold violations)
  - [`timing_report.txt`](../8_signoff_timing_spef/timing_report.txt) · [`power_report.txt`](../8_signoff_timing_spef/power_report.txt) (`0.17507 W`)
- **Physical LVS Logs (`KLayout`)**:
  - Core LVS: [`scl_lvs.log`](../10_physical_verification/scl_lvs.log) — `Congratulations! Netlists match.`
  - Chip LVS: [`scl_chip_lvs.log`](../10_physical_verification/scl_chip_lvs.log) — `Congratulations! Netlists match.`
