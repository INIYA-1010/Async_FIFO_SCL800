# =============================================================================
# Optimized Yosys Synthesis Script — SCL 0.8um CMOS (cp8d_core_typ)
# Timing-driven ABC mapping (-D 5500 ps) for WCLK = 10 ns, RCLK = 15 ns
# Runs opt passes individually without opt_merge so RTL bank-replica FFs survive.
# =============================================================================

set lib_file "/labroot/OpenLane/Asyn_FIFO/config/cp8d_core_typ.lib"
set opt_dir  "/labroot/OpenLane/Asyn_FIFO"

yosys read_liberty -lib $lib_file
yosys read_verilog  "$opt_dir/1_rtl/async_fifo.v"
yosys hierarchy -top async_fifo
yosys proc
yosys opt_expr; yosys opt_muxtree; yosys opt_reduce; yosys opt_rmdff; yosys opt_clean
yosys fsm
yosys opt_expr; yosys opt_muxtree; yosys opt_reduce; yosys opt_rmdff; yosys opt_clean
yosys memory
yosys opt_expr; yosys opt_muxtree; yosys opt_reduce; yosys opt_rmdff; yosys opt_clean
yosys techmap
yosys opt_expr; yosys opt_muxtree; yosys opt_reduce; yosys opt_rmdff; yosys opt_clean
yosys dfflibmap -liberty $lib_file
yosys abc -D 5500 -liberty $lib_file
yosys opt_expr; yosys opt_clean

# Tie-cell insertion
yosys setundef -zero
yosys hilomap -hicell VDDCON TIEHI -locell VSSCON TIELO
yosys opt_clean

yosys stat -liberty $lib_file
yosys write_verilog "$opt_dir/3_synthesis/async_fifo_sys.v"
puts "\[STAGE 1 DONE\]: Optimized synthesis -> $opt_dir/3_synthesis/async_fifo_sys.v"
