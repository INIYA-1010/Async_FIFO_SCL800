# Asynchronous Dual-Clock FIFO (`OS0064`) — RTL-to-GDSII Tape-Out (SCL 0.8 µm CMOS)

[![RTL Simulation CI](https://github.com/INIYA-1010/Async_FIFO_SCL800/actions/workflows/rtl-sim.yml/badge.svg)](https://github.com/INIYA-1010/Async_FIFO_SCL800/actions/workflows/rtl-sim.yml)
![Process](https://img.shields.io/badge/Process-SCL%200.8%C2%B5m%20CP8D%20(5V)-blue)
![Silicon ID](https://img.shields.io/badge/Silicon%20ID-OS0064-informational)
![Package](https://img.shields.io/badge/Die-3mm%20%C3%97%203mm%20frame3mmx3mm%20COB-lightgrey)
![WCLK](https://img.shields.io/badge/WCLK%20Signoff-40.82%20MHz%20(%2B8.33ns)-brightgreen)
![RCLK](https://img.shields.io/badge/RCLK%20Signoff-30.08%20MHz%20(%2B18.10ns)-brightgreen)
![DRC](https://img.shields.io/badge/KLayout%20DRC-0%20Violations-brightgreen)
![LVS](https://img.shields.io/badge/KLayout%20LVS-Clean%20Match-brightgreen)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A tape-out-ready, **16 × 8-bit Cummings-style Asynchronous Dual-Clock FIFO (`Silicon ID: OS0064`)** designed for reliable **Clock-Domain Crossing (CDC)** and fabricated in the **Semi-Conductor Laboratory (SCL) 0.8 µm CP8D CMOS** process (`5.0 V`, 2-metal `metal1`/`metal2`) inside the `frame3mmx3mm` (`3 mm × 3 mm`) COB padframe.

> **PDK & NDA Notice**: Proprietary SCL `0.8 µm` PDK files (`.lib`, `.cdl`, `.gds`, DRC rule decks, extracted SPICE/LVS databases) and large simulation binaries/waveforms (`.vcd`, `.vvp`) are excluded via [`.gitignore`](.gitignore) per SCL NDA terms. All original Verilog RTL, testbenches, flow scripts, SDC constraints, layout visuals, and signoff reports are included under the [MIT License](LICENSE).

**Quick Links**: [Reports Hub](reports/README.md) · [Theory Report](reports/TECHNICAL_REPORT.md) · [Signoff Report](reports/SIGNOFF_REPORT.md) · [CDC Architecture](#cdc-architecture) · [Waveform & Silicon Gallery](#rtl-waveform--silicon-gallery) · [Signoff Metrics](#verification--tape-out-signoff-metrics) · [Chip Pinout](#24-signal-chip-pinout-frame3mmx3mm) · [Run Simulation (No PDK)](#try-it-yourself-rtl-simulation-no-pdk-required)

---

## CDC Architecture

```mermaid
flowchart LR
    W_IN["wclk / wrst_n\nwinc / wdata[7:0]"] --> WP["wptr_full\nBinary -> Gray wptr[4:0]"]
    WP --> WFULL["wfull"]
    WP -->|"wclken & waddr[3:0]"| MEM["Dual-Port fifo_mem\n16 x 8-bit Storage"]
    WP -->|"5-bit Gray wptr"| S_W2R["sync_w2r\n2-FF Synchronizer (rclk)"]
    S_W2R -->|"rq2_wptr"| RP

    R_IN["rclk / rrst_n / rinc"] --> RP["rptr_empty\nBinary -> Gray rptr[4:0]"]
    RP --> REMPTY["rempty"]
    RP -->|"raddr[3:0]"| MEM
    MEM --> RDATA["rdata[7:0]"]
    RP -->|"5-bit Gray rptr"| S_R2W["sync_r2w\n2-FF Synchronizer (wclk)"]
    S_R2W -->|"wq2_rptr"| WP
```

### Key Design Highlights
- **Metastability-Safe CDC**: Multi-bit write/read pointers cross clock domains strictly in **Gray code** through dedicated **2-stage flip-flop synchronizers** (`sync_w2r_inst`, `sync_r2w_inst`).
- **Dual Independent Clocks**: Write domain (`wclk`, `24.50 ns` / `40.82 MHz`) and read domain (`rclk`, `33.25 ns` / `30.08 MHz`) operate completely asynchronously (`set_clock_groups -asynchronous`).
- **Overflow & Underflow Protection**: Internal `wclken = winc & ~wfull` and pointer gating prevent corrupting full storage or advancing pointers when empty.
- **Full Chip Integration (`OS0064`)**: `2548 × 2572 µm` routed core macro centered inside SCL's `3000 × 3000 µm` `frame3mmx3mm` padframe with custom `0.005 µm`-aligned cavity routing and power straps.

---

## RTL Waveform & Silicon Gallery

### RTL Simulation Waveform (Write-to-Full & Read-to-Empty)
![Async FIFO Simulation Waveform](2_tb/async_fifo_waveform.png)

### Physical Layout Views
| Full Chip `OS0064` (`3 mm × 3 mm` COB) | Core Layout Zoom (`async_fifo_core`) | Core Macro (`async_fifo`) |
| :---: | :---: | :---: |
| ![OS0064 Full Chip](9_gds_cdl/async_fifo_chip.png) | ![Core Zoom](9_gds_cdl/async_fifo_core_zoom.png) | ![Macro Layout](9_gds_cdl/async_fifo.png) |

---

## Verification & Tape-Out Signoff Metrics

Full breakdown available in [`reports/SIGNOFF_REPORT.md`](reports/SIGNOFF_REPORT.md) and the [`reports/`](reports/README.md) hub.

| Stage / Check | Tool | Verified Signoff Result |
|---|---|---|
| **RTL Simulation** | Icarus Verilog `11.0` | **`48/48` writes & reads verified, `0` errors (`ALL TESTS PASSED!`)** |
| **Logic Synthesis** | Yosys `0.9` | **`590` `core_cp8d` cells** (`168` FFs: `39 DFCL11`, `128 DFFL11`, `1 DFPR11`; `422` logic/buf) |
| **Floorplan & Routing** | OpenROAD | Core die `2548 × 2572 µm` inside `3 × 3 mm` `frame3mmx3mm`; **`0` detailed-route DRC errors** |
| **Setup Timing (SPEF)** | OpenSTA + OpenRCX | `WCLK` (`24.50 ns` / `40.82 MHz`): **`+8.33 ns` MET** · `RCLK` (`33.25 ns` / `30.08 MHz`): **`+18.10 ns` MET** |
| **Hold Timing (SPEF)** | OpenSTA + OpenRCX | `WCLK`: **`+2.50 ns` MET** · `RCLK`: **`+2.56 ns` MET** · `WNS = 0.00 ns`, `TNS = 0.00 ns` |
| **Physical DRC** | KLayout `0.30.5` | **`0` violations** on both core (`async_fifo`) & full chip (`async_fifo_chip`) |
| **Physical LVS** | KLayout `0.30.5` | **`Congratulations! Netlists match.`** on both core & full chip (`0` mismatches) |

---

## 24-Signal Chip Pinout (`frame3mmx3mm`)

<details>
<summary><b>Click to expand complete 28-pad bonding table (24 signals + VDD/VSS)</b></summary>

| Side | Pad | Cell | Signal | Domain / Direction |
|---|---|---|---|---|
| South | `PAD1`–`PAD3` | `ASPAD00`/`SPAD00`/`ASPAD00` | `wdata[0]`, `winc`, `wrst_n` | Write Domain Inputs |
| South | `PAD4`–`PAD7` | `SPAD00`/`ASPAD00` | `rempty` (out), `rrst_n` (in), `rinc` (in), `rdata[0]` (out) | Read Domain I/O |
| East | `PAD8`–`PAD12` | `SPAD00`/`ASPAD00` | `rclk` (in), `rdata[1]`, `rdata[3]`, `rdata[7]`, `rdata[4]` (out) | Read Domain I/O |
| East | *Pwr* | `PVSS01`, `PVDD01` | `GROUND` (`0 V`), `VDD` (`5.0 V`) | Core & I/O Power |
| North | `PAD13`–`PAD15` | `ASPAD00`/`SPAD00`/`ASPAD00` | `rdata[2]`, `rdata[6]`, `rdata[5]` | Read Domain Outputs |
| North | `PAD16` | `SPAD00` | `wfull` | Write Domain Output |
| North | `PAD17`–`PAD19` | `ASPAD00`/`SPAD00`/`ASPAD00` | `wdata[4]`, `wdata[5]`, `wclk` | Write Domain Inputs |
| West | `PAD20`–`PAD24` | `SPAD00`/`ASPAD00` | `wdata[2]`, `wdata[7]`, `wdata[6]`, `wdata[1]`, `wdata[3]` | Write Domain Inputs |
| West | *Pwr* | `PVDD01`, `PVSS01` | `VDD` (`5.0 V`), `GROUND` (`0 V`) | Core & I/O Power |

</details>

---

## Try It Yourself: RTL Simulation (No PDK Required)

You can compile and run the full dual-clock FIFO testbench right after cloning using only **Icarus Verilog** (verified via GitHub Actions on every push):

```bash
git clone https://github.com/INIYA-1010/Async_FIFO_SCL800.git
cd Async_FIFO_SCL800
iverilog -g2005 -Wall -o sim_rtl.vvp 1_rtl/async_fifo.v 2_tb/async_fifo_tb.v
vvp sim_rtl.vvp
# Optional waveform viewer:
gtkwave async_fifo.vcd
```

---

## Repository Structure

```text
Async_FIFO_SCL800/
├── .github/workflows/        # Automated Icarus Verilog RTL CI workflow
├── 1_rtl/                    # Dual-clock Cummings async FIFO RTL (async_fifo.v)
├── 2_tb/                     # RTL & post-layout testbenches, GTKWave config & waveform PNG
├── 7_routing/                # OpenROAD detailed routing DRC report
├── 8_signoff_timing_spef/    # OpenSTA dual-clock setup/hold & WNS/TNS reports
├── 9_gds_cdl/                # KLayout GDS/CDL integration scripts & chip layout PNGs
├── 10_physical_verification/ # KLayout DRC/LVS scripts & LVS pass logs
├── config/                   # OpenLane/OpenROAD floorplan, PDN, placement, CTS & SDC configs
├── reports/                  # Technical theory report, signoff report & report index hub
├── LICENSE                   # MIT License
└── run_openlane.sh           # End-to-end SCL 0.8um RTL-to-GDSII flow script
```
