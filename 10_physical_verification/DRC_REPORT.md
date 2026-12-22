# Complete KLayout DRC Report — Second Project (`Asyn_FIFO`)

- **Rule Deck**: [cp8d_drc.drc](file:///home/echiphub/Desktop/PDKs/SCL_0.8_%C2%B5m_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks/scl_cp8d/libs.tech/klayout/tech/drc/cp8d_drc.drc) (`71` checks across NWell, Diffusion, Poly, Boron, Contact, Metal1, Via, Metal2, Pad, Guardbar, ERC)
- **Fix Script**: [fix_via_poly_drc.py](file:///labroot/OpenLane/Asyn_FIFO/config/fix_via_poly_drc.py) (automated at the end of Stage 6 in [run_openlane.sh](file:///labroot/OpenLane/Asyn_FIFO/run_openlane.sh))
- **Core GDS (`async_fifo`)**: [async_fifo.gds](file:///labroot/OpenLane/Asyn_FIFO/9_gds_cdl/async_fifo.gds) → [scl_core_drc.txt](file:///labroot/OpenLane/Asyn_FIFO/10_physical_verification/scl_core_drc.txt) (**`0` items**)
- **Full-Chip GDS (`async_fifo_chip`)**: [async_fifo_chip.gds](file:///labroot/OpenLane/Asyn_FIFO/9_gds_cdl/async_fifo_chip.gds) → [scl_chip_drc.txt](file:///labroot/OpenLane/Asyn_FIFO/10_physical_verification/scl_chip_drc.txt) (**`0` items**)

---

## 1. Executive Summary

- **Total Rules Checked**: `71`
- **Clean Rules (`0` violations)**: **`71 / 71`** (`100%` clean on both Core and Full-Chip)
- **Core KLayout DRC Violations**: **`0`**
- **Full-Chip KLayout DRC Violations**: **`0`**
- **Core & Full-Chip KLayout LVS**: **`INFO : Congratulations! Netlists match.`** ([scl_core_lvs.log](file:///labroot/OpenLane/Asyn_FIFO/10_physical_verification/scl_core_lvs.log), [scl_chip_lvs.log](file:///labroot/OpenLane/Asyn_FIFO/10_physical_verification/scl_chip_lvs.log))

---

## 2. How the `8` Previous `9.4.1` Violations (`7` Vias) Were Fixed

OpenROAD `detailed_route` had placed `7` `M2_M1` pin-access vias within `0.05–0.40 µm` of poly fingers because `tech_cp8d.lef` omits a `via`-to-`poly` `1.0 µm` rule during routing. Each site was resolved in [fix_via_poly_drc.py](file:///labroot/OpenLane/Asyn_FIFO/config/fix_via_poly_drc.py):

| Net (`async_fifo_rt.def`) | Original `M2_M1` Via (`µm`) | Underlying Cell | Fix Applied | New Via / Connection | Post-Fix `9.4.1` & `8.x`/`10.x` |
| :--- | :---: | :---: | :--- | :--- | :---: |
| `fifo_mem_inst/_0312_` | `(2189.85, 2138.6)` | `NOR201` | Shifted via `-0.6 µm` along existing `M1`, bridged `M2` | `(2189.25, 2138.6)` | **`0`** |
| `opt_drv_12_s2n_2` | `(1858.35, 1986.9)` | `NOR201` | Shifted via `-0.6 µm` along existing `M1`, bridged `M2` | `(1857.75, 1986.9)` | **`0`** |
| `opt_drv_8_s2n_3` | `(918.45, 1835.2)` | `NOR201` | Jogged `(-0.6, +0.2) µm` on `M1` & bridged `M2` | `(917.85, 1835.4)` | **`0`** |
| `opt_drv_8_s2n_0` | `(961.35, 2138.6)` | `NOR201` | Connected `M1` `(961.35, 2138.6 → 2143.8)` directly to `M1` pin | Via removed | **`0`** |
| `fifo_mem_inst/_0027_` | `(2092.35, 1176.6)` | `NOR201` | Extended existing `M1` directly into `M1` pin `(2096.25, 1176.6)` | Via removed | **`0`** |
| `opt_drv_17_s2n_0` | `(2041.65, 769.6)` | `NOR201` | Shifted via `-0.6 µm` along existing `M1`, bridged `M2` | `(2041.05, 769.6)` | **`0`** |
| `inhold_winc_outn_0` | `(567.45, 769.6)` *(2 items)* | `NND201` | Extended existing `M1` directly into `M1` pin `(571.35, 769.6)` | Via removed | **`0`** |

Post-fix Stages `7–13` were re-executed end-to-end (`RCX SPEF → STA → Core/Chip GDS/CDL → Core/Chip DRC & LVS → SDF Sims → PNGs`), confirming `wns max/min = 0.0000`, `tns max/min = 0.0000`, `0` DRV violators, Core & Chip LVS match, `0` SDF errors, and **`0` DRC items across all `71` rules**.
