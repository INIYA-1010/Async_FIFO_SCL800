#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
PDK_DRC_RULE="/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks/scl_cp8d/libs.tech/klayout/tech/drc/cp8d_drc.drc"

echo "========================================================"
echo " Running KLayout DRC (SCL 0.8um CP8D Design Rules)"
echo "========================================================"

klayout -b -zz \
    -rd input="$ROOT_DIR/9_gds_cdl/async_fifo.gds" \
    -rd top_cell="async_fifo" \
    -rd report1="$SCRIPT_DIR/scl_drc.txt" \
    -r "$PDK_DRC_RULE"

echo "DRC finished. Report generated at $SCRIPT_DIR/scl_drc.txt"
