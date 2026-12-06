#!/usr/bin/env bash
# =============================================================================
#  run_openlane.sh — One-Click RTL-to-GDS for async_fifo (SCL 0.8µm CP8D)
#  Project : /labroot/OpenLane/async_fifo_scl800
#
#  Flow    : RTL → Synthesis → Floorplan → PDN → Placement → CTS →
#            Routing → SPEF → STA → GDS → Chip GDS (with PadFrame)
#
#  Outputs : Written DIRECTLY into the existing numbered stage folders:
#            3_synthesis/ | 4_floorplan/ | 5_placement/ | 6_cts/
#            7_routing/   | 8_signoff_timing_spef/ | 9_gds_cdl/
#            NO separate runs/ folder is created.
#
#  Usage   : ./run_openlane.sh           → full flow, all stages
#            ./run_openlane.sh --from 4  → resume from stage 4 (Floorplan)
#            ./run_openlane.sh --only 1  → run only stage 1 (Synthesis)
# =============================================================================

set -euo pipefail

# ─── Project Root ─────────────────────────────────────────────────────────────
export DESIGN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export DESIGN_NAME="async_fifo"
export DESIGN_TOP_CELL_NAME="async_fifo"

# ─── PDK Environment ──────────────────────────────────────────────────────────
export HOME=/home/echiphub
export MY_DTECH_DIR_PATH="/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d"
export PDK_ROOT="$MY_DTECH_DIR_PATH/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks"
export PDK="scl_cp8d"
export KLAYOUT_PATH="$PDK_ROOT/$PDK/libs.tech/klayout"

# ─── Floorplan / Placement Parameters ────────────────────────────────────────
# OPTIMIZED: Proven core — 31 rows × 396 sites (3.9um) = 1544.4um W × 1521.0um H
# Core origin snapped to site/row grid:
#   X = 129 sites × 3.9um = 503.1um
#   Y = 10  rows  × 50.7um = 507.0um
# Core boundary: (503.1, 507.0) → (2047.5, 2028.0) um
# Die  boundary: (0, 0)         → (2548.0, 2572.0) um
# Margins: L=503.1  R=500.5  B=507  T=544 um
# Logic utilization: ~24%  |  Aspect ratio: 1.02 (W/H) — near-square
export DIE_AREA="0 0 2548.0 2572.0"
export CORE_AREA="503.1 507.0 2047.5 2028.0"
export CLOCK_PERIOD="100"
export PL_TARGET_DENSITY="0.35"
export PLACE_SITE="CORE"

# ─── PadFrame ─────────────────────────────────────────────────────────────────
PADFRAME_GDS="/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/PadFrame_cp8d/Padframe_database/pad_frame_gds/frame3mmx3mm.gds"

# ─── Paths ────────────────────────────────────────────────────────────────────
CFG="$DESIGN_DIR/config"
LOG="$DESIGN_DIR/logs/openlane_full_run.log"
mkdir -p "$DESIGN_DIR/logs"

# ─── Parse Arguments ─────────────────────────────────────────────────────────
FROM_STAGE=1
ONLY_STAGE=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --from) FROM_STAGE="$2"; shift 2 ;;
        --only) ONLY_STAGE="$2"; shift 2 ;;
        *) echo "[WARN] Unknown argument: $1"; shift ;;
    esac
done

# ─── Banner ──────────────────────────────────────────────────────────────────
echo "========================================================================"
echo "  async_fifo — RTL-to-GDS Flow  (SCL 0.8µm CP8D)"
echo "========================================================================"
echo "  DESIGN_DIR   : $DESIGN_DIR"
echo "  PDK          : $PDK_ROOT/$PDK"
echo "  DIE AREA     : $DIE_AREA  |  CORE: $CORE_AREA"
echo "  PADFRAME GDS : $PADFRAME_GDS"
echo "  LOG          : $LOG"
if [[ $ONLY_STAGE -ne 0 ]]; then
    echo "  MODE         : Run ONLY Stage $ONLY_STAGE"
elif [[ $FROM_STAGE -gt 1 ]]; then
    echo "  MODE         : Resume from Stage $FROM_STAGE"
else
    echo "  MODE         : Full flow (Stages 1–10)"
fi
echo "========================================================================"
echo ""

# ─── Pre-flight Checks ───────────────────────────────────────────────────────
fail() { echo "[ERROR] $1"; exit 1; }

command -v yosys    &>/dev/null || fail "yosys not found in PATH"
command -v openroad &>/dev/null || fail "openroad not found in PATH"
command -v klayout  &>/dev/null || fail "klayout not found in PATH"
[[ -d "$PDK_ROOT/$PDK" ]]      || fail "PDK not found: $PDK_ROOT/$PDK"
[[ -f "$DESIGN_DIR/1_rtl/$DESIGN_NAME.v" ]] || fail "RTL missing: 1_rtl/$DESIGN_NAME.v"
[[ -f "$PADFRAME_GDS" ]]       || fail "PadFrame GDS not found: $PADFRAME_GDS"

# ─── Stage Runner ─────────────────────────────────────────────────────────────
run_stage() {
    local stage_num="$1"
    local stage_name="$2"
    local tool="$3"
    local script="$4"

    [[ $ONLY_STAGE -ne 0 && $stage_num -ne $ONLY_STAGE ]] && return 0
    [[ $ONLY_STAGE -eq 0 && $stage_num -lt $FROM_STAGE ]]  && return 0

    echo ""
    echo "────────────────────────────────────────────────────────────────────"
    echo "  STAGE $stage_num : $stage_name"
    echo "  Tool   : $tool"
    echo "  Time   : $(date '+%H:%M:%S')"
    echo "────────────────────────────────────────────────────────────────────"

    if [[ "$tool" == "yosys" ]]; then
        yosys -c "$script" 2>&1 | tee -a "$LOG"
    elif [[ "$tool" == "openroad" ]]; then
        openroad -exit "$script" 2>&1 | tee -a "$LOG"
    elif [[ "$tool" == "klayout" ]]; then
        klayout -b -zz -r "$script" 2>&1 | tee -a "$LOG"
    elif [[ "$tool" == "python3" ]]; then
        python3 "$script" 2>&1 | tee -a "$LOG"
    fi

    local exit_code=${PIPESTATUS[0]}
    if [[ $exit_code -ne 0 ]]; then
        echo ""
        echo "[FAILED] Stage $stage_num: $stage_name  (exit code: $exit_code)"
        echo "         Check log: $LOG"
        exit $exit_code
    fi
    echo "  ✔ Stage $stage_num complete."
}

# ─── Clear log for fresh full run ─────────────────────────────────────────────
[[ $FROM_STAGE -eq 1 && $ONLY_STAGE -eq 0 ]] && > "$LOG"
echo "Starting at $(date '+%Y-%m-%d %H:%M:%S')" | tee -a "$LOG"

# ─── Execute Flow Stages ──────────────────────────────────────────────────────
#       Stage  Name               Tool       Script
run_stage  1  "Synthesis"        yosys     "$CFG/yosys_script.tcl"
run_stage  2  "Floorplan"        openroad  "$CFG/floorplan_cp8d.tcl"
run_stage  3  "PDN"              openroad  "$CFG/pdn_cp8d.tcl"
run_stage  4  "Placement"        openroad  "$CFG/placement_cp8d.tcl"
run_stage  5  "CTS"              openroad  "$CFG/cts_cp8d.tcl"
run_stage  6  "Routing"          openroad  "$CFG/routing_cp8d.tcl"
run_stage  7  "SPEF Extraction"  openroad  "$CFG/rcx_cp8d.tcl"
run_stage  8  "Signoff STA"      openroad  "$CFG/run_optimized_sta.tcl"
run_stage  9  "DEF → GDS"        klayout   "$DESIGN_DIR/9_gds_cdl/def2gds.py"
run_stage 10  "Chip GDS Assembly (Core + PadFrame)" klayout "$DESIGN_DIR/9_gds_cdl/regenerate_chip_gds.py"
run_stage 11  "Export Layout PNG Image" klayout "$DESIGN_DIR/9_gds_cdl/export_layout_image.py"

# ─── Open Final Chip GDS in KLayout GUI ──────────────────────────────────────
CHIP_GDS="$DESIGN_DIR/9_gds_cdl/async_fifo_chip.gds"
LYP_FILE="$PDK_ROOT/$PDK/libs.tech/klayout/tech/scl_cp8d.lyp"

[[ $ONLY_STAGE -ne 0 || $FROM_STAGE -gt 11 ]] && exit 0

echo ""
echo "========================================================================"
echo "  [SUCCESS]  Flow completed at $(date '+%Y-%m-%d %H:%M:%S')"
echo ""
echo "  Outputs:"
echo "    3_synthesis/           → async_fifo_sys.v"
echo "    4_floorplan/           → async_fifo.def, async_fifo_pdn.def"
echo "    5_placement/           → async_fifo_pl.def, async_fifo_plcts.odb"
echo "    6_cts/                 → async_fifo_plcts.def, async_fifo_plcts.odb"
echo "    7_routing/             → async_fifo_rt.def, _rt_sim.v, _rt_pwr.v, drc.rpt"
echo "    8_signoff_timing_spef/ → async_fifo_rt.spef, .sdf, timing reports"
echo "    9_gds_cdl/             → async_fifo.gds, async_fifo_chip.gds (with PadFrame)"
echo "    9_gds_cdl/             → async_fifo_chip.png, async_fifo_core_zoom.png"
echo ""
echo "  Full log: $LOG"
echo "========================================================================"
echo ""
echo "  Opening final chip GDS in KLayout GUI..."
echo "    $CHIP_GDS"
echo ""

# Launch KLayout GUI with the chip GDS (non-blocking)
if [[ -f "$LYP_FILE" ]]; then
    klayout -e -l "$LYP_FILE" "$CHIP_GDS" &
else
    klayout -e "$CHIP_GDS" &
fi
