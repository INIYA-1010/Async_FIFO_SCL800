#!/usr/bin/env bash
# =============================================================================
#  run_openlane.sh — Complete End-to-End Automation for Optimized async_fifo
#  Target  : WCLK = 10.00 ns (100 MHz), RCLK = 15.00 ns (66.67 MHz)
#  Project : /labroot/OpenLane/Asyn_FIFO
#
#  Flow    :
#    Stage  1 : Optimized RTL Synthesis (Yosys)          -> 3_synthesis/
#    Stage  2 : Floorplan & Pin Placement (OpenROAD)     -> 4_floorplan/
#    Stage  3 : Power Distribution Network (OpenROAD)    -> 4_floorplan/
#    Stage  4 : Timing-Driven Placement (OpenROAD)       -> 5_placement/
#    Stage  5 : CTS, DRV Repair & Timing Closure         -> 6_cts/
#    Stage  6 : Global & Detailed Routing (OpenROAD)     -> 7_routing/
#    Stage  7 : SPEF Parasitic Extraction (OpenRCX)      -> 8_signoff_timing_spef/
#    Stage  8 : Post-Route Signoff STA & SDF (OpenSTA)   -> 8_signoff_timing_spef/
#    Stage  9 : Core DEF -> GDS & Core CDL Conversion    -> 9_gds_cdl/
#    Stage 10 : Full-Chip GDS Assembly (Core+PadFrame)   -> 9_gds_cdl/
#    Stage 11 : Core & Full-Chip DRC + LVS (KLayout)     -> 10_physical_verification/
#    Stage 12 : SDF-Annotated Gate-Level Sims (Icarus)   -> 2_tb/
#    Stage 13 : Export Layout PNG Images (KLayout)       -> 9_gds_cdl/
#
#  Usage   : ./run_openlane.sh              # Full automated flow (Stages 1-13)
#            ./run_openlane.sh --from 5     # Resume from Stage 5 (CTS)
#            ./run_openlane.sh --only 8     # Run only Stage 8 (Signoff STA)
#            ./run_openlane.sh --gui        # Open final Chip GDS in KLayout
#            ./run_openlane.sh --help       # Show stage list & options
# =============================================================================

set -euo pipefail

# ─── Workspace & Parent Reference Paths ──────────────────────────────────────
export DESIGN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DESIGN_NAME="async_fifo"
export DESIGN_TOP_CELL_NAME="async_fifo"

# ─── PDK Environment ──────────────────────────────────────────────────────────
export HOME="${HOME:-/home/echiphub}"
export MY_DTECH_DIR_PATH="/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d"
export PDK_ROOT="$MY_DTECH_DIR_PATH/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks"
export PDK="scl_cp8d"
export KLAYOUT_PATH="$PDK_ROOT/$PDK/libs.tech/klayout"

PDK_DIR="$PDK_ROOT/$PDK"
TECH_LEF="$PDK_DIR/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
CORE_LEF="$PDK_DIR/libs.ref/digital_cp8d/lef/core_cp8d.lef"
CORNER_LEF="$PDK_DIR/libs.ref/digital_cp8d/lef/corner_cp8d.lef"
PADS_LEF="$PDK_DIR/libs.ref/digital_cp8d/lef/pads_cp8d.lef"
STD_GDS="$PDK_DIR/libs.ref/digital_cp8d/gds/std_cells_cp8d.gds"
PADS_GDS="$PDK_DIR/libs.ref/digital_cp8d/gds/pads_cp8d.gds"
CORNER_GDS="$PDK_DIR/libs.ref/digital_cp8d/gds/CORNER.gds"
LAYER_MAP="$PDK_DIR/libs.tech/klayout/tech/scl_cp8d.map"
LYP_FILE="$PDK_DIR/libs.tech/klayout/tech/scl_cp8d.lyp"
PDK_VERILOG="$PDK_DIR/libs.ref/digital_cp8d/verilog/cp8d.v"
PDK_DRC_RULE="$PDK_DIR/libs.tech/klayout/tech/drc/cp8d_drc.drc"
PDK_LVS_RULE="$PDK_DIR/libs.tech/klayout/tech/lvs/lvs_os_scl_cp8d.lvs"
PADFRAME_GDS="/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/PadFrame_cp8d/Padframe_database/pad_frame_gds/frame3mmx3mm.gds"

DEF2GDS_PY="$DESIGN_DIR/9_gds_cdl/def2gds.py"
VERILOG2SPICE_PY="$DESIGN_DIR/9_gds_cdl/verilog2spice.py"
FILLER_STUBS_V="$DESIGN_DIR/2_tb/filler_stubs.v"

# ─── Directories ──────────────────────────────────────────────────────────────
CFG="$DESIGN_DIR/config"
LOG_DIR="$DESIGN_DIR/logs"
LOG="$LOG_DIR/openlane_full_run.log"
mkdir -p \
    "$DESIGN_DIR/3_synthesis" \
    "$DESIGN_DIR/4_floorplan" \
    "$DESIGN_DIR/5_placement" \
    "$DESIGN_DIR/6_cts" \
    "$DESIGN_DIR/7_routing" \
    "$DESIGN_DIR/8_signoff_timing_spef" \
    "$DESIGN_DIR/9_gds_cdl" \
    "$DESIGN_DIR/10_physical_verification" \
    "$LOG_DIR"

# ─── CLI Argument Parsing ─────────────────────────────────────────────────────
FROM_STAGE=1
ONLY_STAGE=0
OPEN_GUI=0

show_help() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Options:
  --from N     Start execution at stage N (1..13)
  --only N     Execute only stage N (1..13)
  --gui        Launch KLayout GUI on async_fifo_chip.gds when done
  -h, --help   Show this help message

Stages:
   1  Synthesis (Yosys)
   2  Floorplan (OpenROAD)
   3  Power Distribution Network / PDN (OpenROAD)
   4  Timing-Driven Placement (OpenROAD)
   5  CTS + DRV/Timing Closure (OpenROAD)
   6  Global & Detailed Routing (OpenROAD)
   7  SPEF Parasitic Extraction (OpenRCX)
   8  Signoff STA + SDF Generation (OpenSTA)
   9  Core DEF -> GDS & Core CDL (KLayout + verilog2spice)
  10  Full-Chip GDS Assembly (KLayout: Core + PadFrame + OS0064)
  11  Core & Full-Chip KLayout DRC + LVS
  12  SDF-Annotated Gate-Level & Stress Simulations (Icarus Verilog)
  13  Export Layout PNG Images (KLayout)
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --from)
            [[ $# -ge 2 ]] || { echo "[ERROR] --from requires a stage number"; exit 1; }
            FROM_STAGE="$2"; shift 2 ;;
        --only)
            [[ $# -ge 2 ]] || { echo "[ERROR] --only requires a stage number"; exit 1; }
            ONLY_STAGE="$2"; shift 2 ;;
        --gui)
            OPEN_GUI=1; shift ;;
        -h|--help)
            show_help; exit 0 ;;
        *)
            echo "[ERROR] Unknown argument: $1"; show_help; exit 1 ;;
    esac
done

# ─── Pre-flight Checks ────────────────────────────────────────────────────────
fail() { echo "[ERROR] $1"; exit 1; }

for cmd in yosys openroad klayout python3 iverilog vvp; do
    command -v "$cmd" &>/dev/null || fail "$cmd not found in PATH"
done
[[ -d "$PDK_DIR" ]]                          || fail "PDK not found: $PDK_DIR"
[[ -f "$DESIGN_DIR/1_rtl/$DESIGN_NAME.v" ]]  || fail "RTL missing: $DESIGN_DIR/1_rtl/$DESIGN_NAME.v"
[[ -f "$CFG/async_fifo.sdc" ]]               || fail "SDC missing: $CFG/async_fifo.sdc"
[[ -f "$PADFRAME_GDS" ]]                     || fail "PadFrame GDS missing: $PADFRAME_GDS"
[[ -f "$DEF2GDS_PY" ]]                       || fail "def2gds.py missing: $DEF2GDS_PY"
[[ -f "$VERILOG2SPICE_PY" ]]                 || fail "verilog2spice.py missing: $VERILOG2SPICE_PY"
[[ -f "$DESIGN_DIR/9_gds_cdl/core_iolib_cp8d.cdl" ]] || fail "core_iolib_cp8d.cdl missing in 9_gds_cdl/"
[[ -f "$DESIGN_DIR/9_gds_cdl/async_fifo_chip.cdl" ]] || fail "async_fifo_chip.cdl missing in 9_gds_cdl/"

# ─── Banner ───────────────────────────────────────────────────────────────────
echo "========================================================================"
echo "  async_fifo (100 MHz WCLK / 66.67 MHz RCLK) — Full Automated Flow"
echo "========================================================================"
echo "  DESIGN_DIR   : $DESIGN_DIR"
echo "  PDK          : $PDK_DIR"
echo "  PADFRAME GDS : $PADFRAME_GDS"
echo "  LOG          : $LOG"
if [[ $ONLY_STAGE -ne 0 ]]; then
    echo "  MODE         : Run ONLY Stage $ONLY_STAGE"
elif [[ $FROM_STAGE -gt 1 ]]; then
    echo "  MODE         : Resume from Stage $FROM_STAGE"
else
    echo "  MODE         : Full automated flow (Stages 1-13)"
fi
echo "========================================================================"

[[ $FROM_STAGE -eq 1 && $ONLY_STAGE -eq 0 ]] && : > "$LOG"
echo "Starting at $(date '+%Y-%m-%d %H:%M:%S')" | tee -a "$LOG"

should_run() {
    local stage_num="$1"
    [[ $ONLY_STAGE -ne 0 && $stage_num -ne $ONLY_STAGE ]] && return 1
    [[ $ONLY_STAGE -eq 0 && $stage_num -lt $FROM_STAGE ]] && return 1
    return 0
}

run_cmd_logged() {
    local stage_num="$1"
    local stage_name="$2"
    shift 2

    echo "" | tee -a "$LOG"
    echo "────────────────────────────────────────────────────────────────────" | tee -a "$LOG"
    echo "  STAGE $stage_num : $stage_name" | tee -a "$LOG"
    echo "  Time   : $(date '+%H:%M:%S')" | tee -a "$LOG"
    echo "────────────────────────────────────────────────────────────────────" | tee -a "$LOG"

    set +e
    "$@" 2>&1 | tee -a "$LOG"
    local exit_code=${PIPESTATUS[0]}
    set -e
    if [[ $exit_code -ne 0 ]]; then
        echo "" | tee -a "$LOG"
        echo "[FAILED] Stage $stage_num: $stage_name (exit code: $exit_code)" | tee -a "$LOG"
        echo "         Check log: $LOG" | tee -a "$LOG"
        exit "$exit_code"
    fi
    echo "  ✔ Stage $stage_num complete." | tee -a "$LOG"
}

# ─── Stages 1-8: Synthesis through Signoff STA ────────────────────────────────
should_run 1 && run_cmd_logged 1 "Synthesis (Yosys)" \
    yosys -c "$CFG/yosys_script.tcl"

should_run 2 && run_cmd_logged 2 "Floorplan (OpenROAD)" \
    openroad -exit "$CFG/floorplan_cp8d.tcl"

should_run 3 && run_cmd_logged 3 "Power Distribution Network / PDN (OpenROAD)" \
    openroad -exit "$CFG/pdn_cp8d.tcl"

should_run 4 && run_cmd_logged 4 "Timing-Driven Placement (OpenROAD)" \
    openroad -exit "$CFG/placement_cp8d.tcl"

should_run 5 && run_cmd_logged 5 "CTS & Timing/DRV Closure (OpenROAD)" \
    openroad -exit "$CFG/cts_cp8d.tcl"

stage6_route_and_fix() {
    openroad -exit "$CFG/routing_cp8d.tcl"
    python3 "$CFG/fix_via_poly_drc.py" "$DESIGN_DIR/7_routing/async_fifo_rt.def"
}
should_run 6 && run_cmd_logged 6 "Global & Detailed Routing + 9.4.1 Via Fix (OpenROAD)" stage6_route_and_fix

should_run 7 && run_cmd_logged 7 "Parasitic Extraction / SPEF (OpenRCX)" \
    openroad -exit "$CFG/rcx_cp8d.tcl"

should_run 8 && run_cmd_logged 8 "Signoff STA & SDF Export (OpenSTA)" \
    openroad -exit "$CFG/run_sta.tcl"

# ─── Stage 9: Core DEF -> GDS & Core CDL ──────────────────────────────────────
stage9_core_gds_cdl() {
    klayout -b -zz \
        -rd in_def="$DESIGN_DIR/7_routing/async_fifo_rt.def" \
        -rd out_gds="$DESIGN_DIR/9_gds_cdl/async_fifo.gds" \
        -rd tech_lef="$TECH_LEF" \
        -rd cell_lefs="$CORE_LEF,$CORNER_LEF,$PADS_LEF" \
        -rd in_gds="$STD_GDS,$PADS_GDS,$CORNER_GDS" \
        -rd layer_map="$LAYER_MAP" \
        -r "$DEF2GDS_PY" | tee "$DESIGN_DIR/9_gds_cdl/core_gds.log"

    python3 "$VERILOG2SPICE_PY" \
        -spice "$DESIGN_DIR/9_gds_cdl/core_iolib_cp8d.cdl" \
        -verilog "$DESIGN_DIR/7_routing/async_fifo_rt_pwr.v" \
        -output "$DESIGN_DIR/9_gds_cdl/async_fifo.cdl" \
        -pos_pwr VDD \
        -neg_pwr GROUND \
        | tee "$DESIGN_DIR/9_gds_cdl/core_cdl.log"
}
should_run 9 && run_cmd_logged 9 "Core DEF -> GDS & Core CDL" stage9_core_gds_cdl

# ─── Stage 10: Full-Chip GDS Assembly ─────────────────────────────────────────
should_run 10 && run_cmd_logged 10 "Full-Chip GDS Assembly (Core + PadFrame + OS0064)" \
    klayout -b -zz -r "$DESIGN_DIR/9_gds_cdl/regenerate_chip_gds.py"

# ─── Stage 11: Physical Verification (Core & Full-Chip DRC + LVS) ─────────────
stage11_phys_verif() {
    local pv="$DESIGN_DIR/10_physical_verification"
    local gds="$DESIGN_DIR/9_gds_cdl"

    echo "--- Core KLayout DRC ---"
    klayout -b -zz \
        -rd input="$gds/async_fifo.gds" \
        -rd top_cell="async_fifo" \
        -rd report1="$pv/scl_core_drc.txt" \
        -r "$PDK_DRC_RULE" | tee "$pv/core_drc.log"

    echo "--- Core KLayout LVS ---"
    (
        cd "$pv"
        klayout -b -zz \
            -rd input="$gds/async_fifo.gds" \
            -rd schematic1="$gds/async_fifo.cdl" \
            -rd target_netlist1="$pv/async_fifo_extracted.cir" \
            -rd report="$pv/async_fifo.lvsdb" \
            -r "$PDK_LVS_RULE" | tee "$pv/scl_core_lvs.log"
    )
    grep -q "Congratulations! Netlists match." "$pv/scl_core_lvs.log" \
        || { echo "[ERROR] Core LVS mismatch! Check $pv/scl_core_lvs.log"; return 1; }

    echo "--- Full-Chip KLayout DRC ---"
    klayout -b -zz \
        -rd input="$gds/async_fifo_chip.gds" \
        -rd top_cell="async_fifo_chip" \
        -rd report1="$pv/scl_chip_drc.txt" \
        -r "$PDK_DRC_RULE" | tee "$pv/chip_drc.log"

    echo "--- Full-Chip KLayout LVS ---"
    (
        cd "$pv"
        klayout -b -zz \
            -rd input="$gds/async_fifo_chip.gds" \
            -rd top_cell="async_fifo_chip" \
            -rd schematic1="$gds/async_fifo_chip.cdl" \
            -rd target_netlist1="$pv/async_fifo_chip_extracted.cir" \
            -rd report="$pv/async_fifo_chip.lvsdb" \
            -r "$PDK_LVS_RULE" | tee "$pv/scl_chip_lvs.log"
    )
    grep -q "Congratulations! Netlists match." "$pv/scl_chip_lvs.log" \
        || { echo "[ERROR] Full-Chip LVS mismatch! Check $pv/scl_chip_lvs.log"; return 1; }

    local core_drc chip_drc
    core_drc=$(grep -c "<item>" "$pv/scl_core_drc.txt" || true)
    chip_drc=$(grep -c "<item>" "$pv/scl_chip_drc.txt" || true)
    echo "DRC Summary: Core items=$core_drc, Full-Chip items=$chip_drc"
    echo "LVS Summary: Core=MATCH, Full-Chip=MATCH"
}
should_run 11 && run_cmd_logged 11 "Physical Verification (Core & Chip DRC + LVS)" stage11_phys_verif

# ─── Stage 12: SDF-Annotated Gate-Level Simulations ───────────────────────────
stage12_sdf_sims() {
    local tb="$DESIGN_DIR/2_tb"
    local netlist="$DESIGN_DIR/7_routing/async_fifo_rt_sim.v"

    echo "--- Compiling & Running Post-Layout SDF Simulation ---"
    iverilog -g2005 -gspecify -Ttyp -o "$tb/sim_sdf.vvp" \
        "$PDK_VERILOG" \
        "$FILLER_STUBS_V" \
        "$netlist" \
        "$tb/tb_async_fifo_postlay.v" \
        2>&1 | tee "$tb/sdf_postlay_compile.log"
    vvp "$tb/sim_sdf.vvp" 2>&1 | tee "$tb/sdf_postlay.log"
    grep -q "Total Errors : 0" "$tb/sdf_postlay.log" \
        || { echo "[ERROR] Post-layout SDF test reported errors!"; return 1; }

    echo "--- Compiling & Running SDF Stress Simulation ---"
    iverilog -g2005 -gspecify -Ttyp -o "$tb/sim_sdf_stress.vvp" \
        "$PDK_VERILOG" \
        "$FILLER_STUBS_V" \
        "$netlist" \
        "$tb/tb_sdf_stress.v" \
        2>&1 | tee "$tb/sdf_stress_compile.log"
    vvp "$tb/sim_sdf_stress.vvp" 2>&1 | tee "$tb/sdf_stress.log"
    grep -q "SDF_STRESS_PASS:.*errors=0" "$tb/sdf_stress.log" \
        || { echo "[ERROR] SDF stress test reported errors!"; return 1; }
}
should_run 12 && run_cmd_logged 12 "SDF-Annotated Post-Layout Simulations (Icarus Verilog)" stage12_sdf_sims

# ─── Stage 13: Export Layout PNG Images ───────────────────────────────────────
should_run 13 && run_cmd_logged 13 "Export Layout PNG Images (KLayout)" \
    klayout -b -zz -r "$DESIGN_DIR/9_gds_cdl/export_layout_image.py"

# ─── Final Summary & Optional GUI ─────────────────────────────────────────────
CHIP_GDS="$DESIGN_DIR/9_gds_cdl/async_fifo_chip.gds"
echo ""
echo "========================================================================"
echo "  [SUCCESS] Flow completed at $(date '+%Y-%m-%d %H:%M:%S')"
echo ""
echo "  Key Outputs ($DESIGN_DIR):"
echo "    3_synthesis/              -> async_fifo_sys.v"
echo "    4_floorplan/              -> async_fifo.def, async_fifo_pdn.def"
echo "    5_placement/              -> async_fifo_pl.def, async_fifo_plcts.odb"
echo "    6_cts/                    -> async_fifo_plcts.def, async_fifo_plcts.odb"
echo "    7_routing/                -> async_fifo_rt.def, _rt_sim.v, _rt_pwr.v"
echo "    8_signoff_timing_spef/    -> async_fifo_rt.{spef,sdf}, STA/DRV/power reports"
echo "    9_gds_cdl/                -> async_fifo.{gds,cdl}, async_fifo_chip.{gds,cdl}, *.png"
echo "    10_physical_verification/ -> scl_{core,chip}_{drc.txt,lvs.log}"
echo "    2_tb/                     -> sdf_postlay.log, sdf_stress.log"
echo "  Full log: $LOG"
echo "========================================================================"

if [[ $OPEN_GUI -eq 1 && -f "$CHIP_GDS" ]]; then
    echo "Launching KLayout GUI: $CHIP_GDS"
    if [[ -f "$LYP_FILE" ]]; then
        klayout -e -l "$LYP_FILE" "$CHIP_GDS" &
    else
        klayout -e "$CHIP_GDS" &
    fi
fi
