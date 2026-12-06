# Asynchronous Dual-Clock FIFO (`OS0064`) — Tape-Out-Ready CDC Silicon (`SCL 0.8 µm CMOS`)

[![RTL Simulation CI](https://github.com/INIYA-1010/Async_FIFO_SCL800/actions/workflows/rtl-sim.yml/badge.svg)](https://github.com/INIYA-1010/Async_FIFO_SCL800/actions/workflows/rtl-sim.yml)
![Process](https://img.shields.io/badge/Process-SCL%200.8%C2%B5m%20CP8D%20(5V)-blue)
![Silicon ID](https://img.shields.io/badge/Silicon%20ID-OS0064-informational)
![Package](https://img.shields.io/badge/Die-3mm%20%C3%97%203mm%20frame3mmx3mm%20COB-lightgrey)
![WCLK](https://img.shields.io/badge/WCLK%20Signoff-40.82%20MHz%20(%2B8.33ns)-brightgreen)
![RCLK](https://img.shields.io/badge/RCLK%20Signoff-30.08%20MHz%20(%2B18.10ns)-brightgreen)
![DRC](https://img.shields.io/badge/KLayout%20DRC-0%20Violations-brightgreen)
![LVS](https://img.shields.io/badge/KLayout%20LVS-Clean%20Match-brightgreen)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

**Async FIFO (`OS0064`)** is a complete **RTL-to-GDSII silicon-ready `16 × 8-bit` Cummings Asynchronous Dual-Clock FIFO** designed for reliable **Clock-Domain Crossing (CDC)** on the **Semi-Conductor Laboratory (SCL) 0.8 µm CP8D CMOS** process (`5.0 V`, 2-metal `metal1`/`metal2`) inside the `frame3mmx3mm` (`3 mm × 3 mm`) COB padframe.

Every stage — from behavioral RTL and CDC verification through synthesis, floorplanning, dual-clock CTS, detailed routing, parasitic extraction, static timing signoff, full-chip padframe assembly, DRC, and deep-mode LVS — is automated and signoff-clean for Multi-Project Wafer (MPW) fabrication.

> **PDK & NDA Notice**: Proprietary SCL `0.8 µm` PDK files (`.lib`, `.cdl`, `.gds`, DRC rule decks, extracted SPICE/LVS databases) and large simulation binaries/waveforms (`.vcd`, `.vvp`) are excluded via [`.gitignore`](.gitignore) per SCL NDA terms. All original Verilog RTL, testbenches, flow scripts, SDC constraints, layout visuals, and signoff reports are open-source under the [MIT License](LICENSE).

**Quick Links**: [Reports Hub](reports/README.md) · [Theory Report](reports/TECHNICAL_REPORT.md) · [Signoff Report](reports/SIGNOFF_REPORT.md) · [CDC Architecture](#cdc-architecture) · [Interface & Logic](#module-interface--gray-code-logic) · [Waveform & Silicon Gallery](#rtl-waveform--silicon-gallery) · [Signoff Metrics](#verification--tape-out-signoff-metrics) · [Chip Pinout](#24-signal-chip-pinout-frame3mmx3mm) · [Run Simulation (No PDK)](#try-it-yourself-rtl-simulation-no-pdk-required)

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
- **Metastability-Safe Gray-Code CDC**: Multi-bit `5-bit` pointers change strictly 1 bit per step and cross domains via dedicated 2-stage flip-flop synchronizers (`sync_w2r_inst`, `sync_r2w_inst`).
- **True Asynchronous Dual Clocks**: Write (`WCLK`: `24.50 ns` / `40.82 MHz`) and Read (`RCLK`: `33.25 ns` / `30.08 MHz`) domains run independently (`set_clock_groups -asynchronous`) with balanced CTS trees.
- **Overflow & Underflow Guards**: Internal write gating (`wclken = winc & ~wfull`) and read pointer gating (`rinc & ~rempty`) protect data integrity during boundary stalls.
- **Full-Chip Padframe Integration (`OS0064`)**: `2548 × 2572 µm` routed core macro centered inside SCL's `3000 × 3000 µm` `frame3mmx3mm` die with `0.005 µm`-snapped planar cavity routing and VDD/GROUND straps.

---

## Module Interface & Gray-Code Logic

**Top Module**: `async_fifo` ([`1_rtl/async_fifo.v`](1_rtl/async_fifo.v)) — Parameters: `DATA_WIDTH = 8`, `ADDR_WIDTH = 4` (`DEPTH = 16`)

### External Ports
| Signal | Width | Domain | Direction | Description |
|---|---|---|---|---|
| `wclk` | `1` | Write | Input | Write clock (`24.50 ns` / `40.82 MHz` signoff) |
| `wrst_n` | `1` | Write | Input | Active-low asynchronous write reset |
| `winc` | `1` | Write | Input | Write enable request (ignored when `wfull == 1`) |
| `wdata` | `8` | Write | Input | Input data byte written on `posedge wclk` |
| `wfull` | `1` | Write | Output | Asserted high when FIFO reaches `16` entries (`0` on reset) |
| `rclk` | `1` | Read | Input | Read clock (`33.25 ns` / `30.08 MHz` signoff) |
| `rrst_n` | `1` | Read | Input | Active-low asynchronous read reset |
| `rinc` | `1` | Read | Input | Read advance request (ignored when `rempty == 1`) |
| `rdata` | `8` | Read | Output | Output data byte indexed by `raddr[3:0]` |
| `rempty` | `1` | Read | Output | Asserted high when FIFO is empty (`1` on reset) |

### Submodule & Flag Mechanism
| Module | Function | Key Equation |
|---|---|---|
| `wptr_full` | 5-bit Gray write pointer & full flag | `wfull_val = (wgraynext == {~wq2_rptr[4:3], wq2_rptr[2:0]})` |
| `rptr_empty` | 5-bit Gray read pointer & empty flag | `rempty_val = (rgraynext == rq2_wptr)` |
| `sync_2ff` (×2) | Dual-stage CDC pointer synchronizers | Two cascaded flip-flops per Gray pointer bit (`WIDTH = 5`) |
| `fifo_mem` | 16 × 8-bit dual-port storage array | Write on `posedge wclk` when `wclken = winc & ~wfull`; continuous read |

---

## RTL Waveform & Silicon Gallery

### RTL Simulation Waveform (Write-to-Full `0xA0..0xAF` & Read-to-Empty)
![Async FIFO Simulation Waveform](2_tb/async_fifo_waveform.png)

### Physical Layout Views (`frame3mmx3mm` + `OS0064`)
| Full Chip `OS0064` (`3 mm × 3 mm` COB) | Core Layout Zoom (`async_fifo_core`) | Core Macro (`async_fifo`) |
| :---: | :---: | :---: |
| ![OS0064 Full Chip](9_gds_cdl/async_fifo_chip.png) | ![Core Zoom](9_gds_cdl/async_fifo_core_zoom.png) | ![Macro Layout](9_gds_cdl/async_fifo.png) |

---

## Automated RTL-to-GDSII & Signoff Flow

```mermaid
flowchart LR
    S1["1. Yosys\n590 Std Cells"] --> S2["2-3. OpenROAD\nFloorplan & PDN"]
    S2 --> S3["4-6. OpenROAD\nPlace, Dual-CTS & Route"]
    S3 --> S4["7-8. OpenRCX & STA\nSPEF + SDF Signoff"]
    S4 --> S5["9-11. KLayout\nGDS + frame3mmx3mm"]
    S5 --> S6["DRC & Deep LVS\n0 Errors / Match"]
```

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

> **Clock Note**: Behavioral zero-delay RTL simulation ([`async_fifo_tb.v`](2_tb/async_fifo_tb.v)) exercises `wclk = 100 MHz` (`10 ns`) and `rclk = 66.67 MHz` (`15 ns`) for fast asynchronous edge collision testing, while post-route silicon STA ([`async_fifo.sdc`](config/async_fifo.sdc)) is signed off with real `0.8 µm` SPEF RC delays at **`40.82 MHz` (`WCLK`)** and **`30.08 MHz` (`RCLK`)**.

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

### Full Physical Flow (Requires SCL `0.8 µm` CP8D PDK + OpenROAD / Yosys / KLayout)
```bash
./run_openlane.sh              # Run full automated Stages 1–11 flow
./run_openlane.sh --only 8     # Run signoff STA only
./10_physical_verification/run_drc.sh
./10_physical_verification/run_chip_lvs.sh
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
