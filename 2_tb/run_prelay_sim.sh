#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"

echo "========================================================"
echo " Running Pre-Layout RTL Simulation (Icarus Verilog)"
echo "========================================================"

cd "$SCRIPT_DIR"

iverilog -g2005 -o "$SCRIPT_DIR/async_fifo_prelay.vvp" \
    "$ROOT_DIR/1_rtl/async_fifo.v" \
    "$SCRIPT_DIR/async_fifo_tb.v"

vvp "$SCRIPT_DIR/async_fifo_prelay.vvp"
