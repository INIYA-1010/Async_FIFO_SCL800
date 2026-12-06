# Asynchronous Dual-Clock FIFO (`OS0064`) — Theory & Technical Architecture Report

A theory-grounded technical reference detailing the **Clock-Domain Crossing (CDC)** architecture, Gray-code pointer logic, full/empty detection, physical implementation, and signoff verification of the **16 × 8-bit Asynchronous Dual-Clock FIFO (`Silicon ID: OS0064`)**.

---

## 1. Design Motivation & System Concept

When two digital subsystems run on unrelated clock frequencies or phases (for example, a microcontroller running at one clock and a UART or peripheral running on another), directly transferring multi-bit buses causes **metastability** and **data corruption**.

This chip implements a parameterized (`DATA_WIDTH = 8`, `ADDR_WIDTH = 4`, depth = `16`) **Cummings-style Dual-Clock Asynchronous FIFO** fabricated in a **5.0 V, 2-metal `0.8 µm` CMOS** process inside a **`3 mm × 3 mm` (`frame3mmx3mm`)** COB die.

---

## 2. CDC & Gray-Code Architecture Theory

### 2.1 Why Binary Pointers Fail Across Clock Domains
If an incrementing multi-bit binary pointer (such as `0111 → 1000`, where 4 bits switch simultaneously) crosses asynchronously into another clock domain, setup/hold violations can cause different flip-flops to capture old vs. new bit values on the same edge—creating an invalid ghost address (e.g., `1111` or `0000`).

### 2.2 Gray-Code Pointer Synchronization (`rptr_empty`, `wptr_full`, `sync_2ff`)
Pico-scale **Gray codes** change **strictly 1 bit per increment**, guaranteeing that even if a synchronizing edge lands mid-transition, the destination domain captures either the previous count or the next adjacent count—never a corrupted jump:
- **Binary-to-Gray conversion**: `gray = (bin >> 1) ^ bin`
- **2-Stage Flip-Flop Synchronizers (`sync_2ff`)**:
  - `sync_w2r_inst`: Synchronizes 5-bit Gray write pointer `wptr[4:0]` into `rclk` domain (`rq2_wptr`).
  - `sync_r2w_inst`: Synchronizes 5-bit Gray read pointer `rptr[4:0]` into `wclk` domain (`wq2_rptr`).
- **Dual-Clock Independence**: `set_clock_groups -asynchronous` separates `WCLK` (`24.50 ns` / `40.82 MHz`) and `RCLK` (`33.25 ns` / `30.08 MHz`) during Static Timing Analysis.

---

## 3. Full & Empty Flag Generation Theory

With `ADDR_WIDTH = 4` (`16` entries), pointers use **`ADDR_WIDTH + 1 = 5` bits** (`[4:0]`):
- Lower `4` bits (`[3:0]`) index the 16-entry `fifo_mem` storage array (`waddr`, `raddr`).
- The extra MSB (`[4]`) tracks wrap-around lap parity so **full** and **empty** conditions are distinguishable:

| Condition | Domain | Comparison Formula | Physical Meaning |
|---|---|---|---|
| **Empty (`rempty`)** | `rclk` | `rgraynext == rq2_wptr` | All `5` Gray bits match — read pointer has caught up to synchronized write pointer |
| **Full (`wfull`)** | `wclk` | `wgraynext == {~wq2_rptr[4:3], wq2_rptr[2:0]}` | Both MSB (`[4]`) and 2nd MSB (`[3]`) are inverted while lower bits `[2:0]` match — write pointer is one full `16`-entry lap ahead |

### Conservative Flag De-Assertion (No Overflow / Underflow)
Because `rq2_wptr` and `wq2_rptr` pass through 2-stage synchronizers:
- `wfull` asserts **immediately** in the `wclk` cycle hitting depth `16`, and clears slightly conservatively after `2 rclk + 2 wclk` cycles (preventing false overwrite).
- `rempty` asserts **immediately** on draining the last byte, and clears slightly conservatively after new writes sync into `rclk` (preventing false underflow reads).

### Dual-Port Register Array (`fifo_mem`)
- Write port writes on `posedge wclk` only when `wclken = winc & ~wfull` (write-protect guard).
- Read port exposes `rdata = mem[raddr]` continuously (First-Word Fall-Through style ready before asserting `rinc` when `~rempty`).

---

## 4. Physical Implementation & Signoff Summary

| Stage | Theoretical Purpose | Measured Result |
|---|---|---|
| **Logic Synthesis (`Yosys`)** | Map storage array, Gray counters & 2-FF syncs to SCL cells | **`590` cells** (`168` FFs: `39` `DFCL11`, `128` `DFFL11`, `1` `DFPR11`; `422` logic/buffer cells) |
| **Floorplan & PDN (`OpenROAD`)** | Core sizing & 2-metal power grid with track channels | `2548 × 2572 µm` core die (`1544.4 × 1521.0 µm` logic area) centered in `3000 × 3000 µm` `frame3mmx3mm` |
| **Detailed Routing (`OpenROAD`)** | `metal1` / `metal2` routing closure | **`0` detailed-route DRC violations** |
| **Signoff STA (`OpenRCX` + `OpenSTA`)** | Propagated dual-clock setup/hold checks on extracted SPEF | `WCLK` (`24.50 ns`): **`+8.33 ns`** setup / **`+2.50 ns`** hold; `RCLK` (`33.25 ns`): **`+18.10 ns`** setup / **`+2.56 ns`** hold (`WNS/TNS = 0.00 ns`) |
| **Physical Verification (`KLayout`)** | Foundry DRC + Deep-mode LVS on core & full chip | **`0` DRC violations**; **`Congratulations! Netlists match.`** on both core and `async_fifo_chip` |
| **Functional Simulation (`Icarus Verilog`)** | Full/empty boundary & asynchronous concurrent R/W bursts | **`48/48` writes & reads verified, `0` errors** |

---

## 5. Hardware Integration & Multi-Chip Use
- Interfaces directly to `5.0 V` CMOS processors (such as **PicoRISC-8 `OS0356`**) on the write side (`wclk`, `wrst_n`, `winc`, `wdata[7:0]`, `wfull`) and external baud/serial peripherals (such as a `UART` IC) on the read side (`rclk`, `rrst_n`, `rinc`, `rdata[7:0]`, `rempty`).
- Per SCL `0.8 µm` passive padframe practice, buffer output LEDs through external `5 V` CMOS buffers (`74HC541`/`244`) and add `0.1 µF` decoupling across both `VDD`/`VSS` pad pairs.
