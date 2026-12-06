# =============================================================================
# Yosys Synthesis Script — SCL 0.8um CMOS (cp8d_core_typ)
# Input  : 1_rtl/async_fifo.v
# Output : 3_synthesis/async_fifo_sys.v   ← directly into existing folder
# =============================================================================

set lib_file "$::env(DESIGN_DIR)/config/cp8d_core_typ.lib"
if { ![file exists $lib_file] } {
    set lib_file "$::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lib/cp8d_core_typ.lib"
}

yosys read_liberty -lib $lib_file
yosys read_verilog  $::env(DESIGN_DIR)/1_rtl/$::env(DESIGN_NAME).v
yosys hierarchy -top $::env(DESIGN_TOP_CELL_NAME)
yosys opt; yosys proc; yosys fsm; yosys opt; yosys memory; yosys opt
yosys techmap; yosys opt;
yosys dfflibmap -liberty $lib_file
yosys abc -liberty $lib_file
yosys opt; yosys clean;

# Tie-cell insertion
yosys setundef -zero
yosys hilomap -hicell VDDCON TIEHI -locell VSSCON TIELO
yosys opt_clean

# Write directly into 3_synthesis/
yosys write_verilog $::env(DESIGN_DIR)/3_synthesis/$::env(DESIGN_NAME)_sys.v

puts "\[STAGE 1 DONE\]: Synthesis netlist → 3_synthesis/$::env(DESIGN_NAME)_sys.v"
