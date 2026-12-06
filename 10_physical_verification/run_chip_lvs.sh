#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
PDK_LVS_RULE="/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks/scl_cp8d/libs.tech/klayout/tech/lvs/lvs_os_scl_cp8d.lvs"

echo "========================================================"
echo " Running Full-Chip KLayout LVS (SCL 0.8um CP8D LVS Runset)"
echo "========================================================"

cd "$SCRIPT_DIR"

klayout -b -zz \
    -rd input="$ROOT_DIR/9_gds_cdl/async_fifo_chip.gds" \
    -rd top_cell="async_fifo_chip" \
    -rd schematic1="$ROOT_DIR/9_gds_cdl/async_fifo_chip.cdl" \
    -rd target_netlist1="$SCRIPT_DIR/async_fifo_chip_extracted.cir" \
    -rd report="$SCRIPT_DIR/async_fifo_chip.lvsdb" \
    -r "$PDK_LVS_RULE" | tee "$SCRIPT_DIR/scl_chip_lvs.log"

echo "Full-chip LVS finished. Report generated at $SCRIPT_DIR/async_fifo_chip.lvsdb"
