# =============================================================================
# script_openlane.tcl — Standalone stage orchestrator (called by run_openlane.sh)
#
# NOTE: This file is kept for reference only.
#       The master run is now done directly via run_openlane.sh which calls
#       yosys and openroad per stage — no OpenLane flow.tcl / runs/ needed.
#
# Each stage script reads from the previous stage folder and writes
# directly into the next numbered folder in the project root.
#
#   Stage 1: config/yosys_script.tcl    → 3_synthesis/
#   Stage 2: config/floorplan_cp8d.tcl  → 4_floorplan/
#   Stage 3: config/pdn_cp8d.tcl        → 4_floorplan/
#   Stage 4: config/placement_cp8d.tcl  → 5_placement/
#   Stage 5: config/cts_cp8d.tcl        → 6_cts/
#   Stage 6: config/routing_cp8d.tcl    → 7_routing/
#   Stage 7: config/rcx_cp8d.tcl        → 8_signoff_timing_spef/
#   Stage 8: config/run_optimized_sta.tcl → 8_signoff_timing_spef/
# =============================================================================
