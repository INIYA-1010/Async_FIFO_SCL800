source /labroot/OpenLane/flow.tcl
prep -design /labroot/OpenLane/async_fifo_scl800 -tag RUN_AUTO -overwrite
source $::env(DESIGN_DIR)/config/script_openlane.tcl
puts "\[SUCCESS\]: SCL 0.8um RTL-to-DEF flow completed successfully."
exit 0
