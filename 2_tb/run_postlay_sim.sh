#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
PDK_VERILOG="/home/echiphub/Desktop/PDKs/SCL_0.8_µm_PDK/SCL_CP8D_PDK_v1/digital_cp8d/my_dtech_cp8d/Open_Source_SCL_0.8micron_PDK_digital/open_source_scl_cp8d/open_pdks/scl_cp8d/libs.ref/digital_cp8d/verilog/cp8d.v"

echo "========================================================"
echo " Running Post-Layout Gate Simulation (SCL 0.8um Models)"
echo "========================================================"

iverilog -g2005 -Tmax -o "$SCRIPT_DIR/async_fifo_postlay.vvp" \
    "$PDK_VERILOG" \
    "$SCRIPT_DIR/filler_stubs.v" \
    "$ROOT_DIR/7_routing/async_fifo_rt_sim.v" \
    "$SCRIPT_DIR/tb_async_fifo_postlay.v"

vvp "$SCRIPT_DIR/async_fifo_postlay.vvp"
