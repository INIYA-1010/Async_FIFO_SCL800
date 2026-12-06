# =============================================================================
# CTS & DRV/Timing Optimization Script — SCL 0.8um CMOS (cp8d_core_typ)
# Dual-clock: WCLK (24.50 ns) + RCLK (33.25 ns) | High-drive INVR04/INVR05 Opt
# Input  : 5_placement/async_fifo_plcts.odb
# Output : 6_cts/async_fifo_plcts.{def,odb}
# =============================================================================

read_liberty $::env(DESIGN_DIR)/config/cp8d_core_typ.lib

read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/core_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/pads_cp8d.lef
read_lef $::env(PDK_ROOT)/$::env(PDK)/libs.ref/digital_cp8d/lef/corner_cp8d.lef

read_db $::env(DESIGN_DIR)/5_placement/$::env(DESIGN_NAME)_plcts.odb

set_cmd_units -time ns -capacitance pF -resistance kOhm -voltage V -current mA
read_sdc $::env(DESIGN_DIR)/config/$::env(DESIGN_NAME).sdc

# Calibrated RC per um matching SCL 0.8um OpenRCX SPEF
set_wire_rc -signal -resistance 3.5e-5 -capacitance 6.2e-5
set_wire_rc -clock  -resistance 3.5e-5 -capacitance 6.2e-5

# Uniform INVR05 CTS (0.348 pF drive, max_fanout 24, no dummy loads)
clock_tree_synthesis \
    -root_buf INVR05 \
    -buf_list "INVR05" \
    -sink_clustering_enable \
    -sink_clustering_size 4 \
    -sink_clustering_max_diameter 250 \
    -sink_buffer_max_cap_derate 0.40 \
    -dont_use_dummy_load

repair_clock_nets

set block [ord::get_db_block]
set db [ord::get_db]

# Split any net cleanly using balanced even-parity INVR04 -> K x INVR05 stages
# (or compact 2-cell INVR03 -> INVR05 buffer when k_stage2 == 1).
proc split_net_invr_tree {net_obj tag k_stage2} {
    set block [ord::get_db_block]
    set db [ord::get_db]
    set inv3 [$db findMaster "INVR03"]
    set inv4 [$db findMaster "INVR04"]
    set inv5 [$db findMaster "INVR05"]
    set drv ""
    set sinks {}
    foreach it [$net_obj getITerms] {
        if {[$it isOutputSignal]} { set drv $it }
        if {[$it isInputSignal]} { lappend sinks $it }
    }
    if {$drv eq "" || [llength $sinks] < 2} { return }
    set loc [[$drv getInst] getLocation]
    set rx [lindex $loc 0]
    set ry [lindex $loc 1]

    if {$k_stage2 <= 1} {
        # 2-cell even-parity high-drive buffer (INVR03 -> INVR05: max_cap=0.348 pF, max_fan=24)
        set b1 [odb::dbInst_create $block $inv3 "opt_${tag}_s1_0"]
        $b1 setLocation $rx $ry
        $b1 setPlacementStatus PLACED
        [$b1 findITerm "IN1"] connect $net_obj
        set n1 [odb::dbNet_create $block "opt_${tag}_s1n_0"]
        [$b1 findITerm "OUT1"] connect $n1

        set b2 [odb::dbInst_create $block $inv5 "opt_${tag}_s2_0"]
        $b2 setLocation $rx $ry
        $b2 setPlacementStatus PLACED
        [$b2 findITerm "IN1"] connect $n1
        set n2 [odb::dbNet_create $block "opt_${tag}_s2n_0"]
        [$b2 findITerm "OUT1"] connect $n2

        foreach sit $sinks {
            $sit disconnect
            $sit connect $n2
        }
        return
    }

    set sorted_sinks [lsort -command {apply {{a b} {
        set la [[$a getInst] getLocation]
        set lb [[$b getInst] getLocation]
        expr {[lindex $la 0] - [lindex $lb 0]}
    }}} $sinks]
    set n_sinks [llength $sorted_sinks]

    # Max 4 INVR05 per INVR04 (4 * 0.046 pF + wire < 0.295 pF INVR04 limit)
    set n_s1 [expr {($k_stage2 + 3) / 4}]
    set s1_nets {}
    for {set i 0} {$i < $n_s1} {incr i} {
        set b1 [odb::dbInst_create $block $inv4 "opt_${tag}_s1_${i}"]
        $b1 setLocation $rx $ry
        $b1 setPlacementStatus PLACED
        [$b1 findITerm "IN1"] connect $net_obj
        set n1 [odb::dbNet_create $block "opt_${tag}_s1n_${i}"]
        [$b1 findITerm "OUT1"] connect $n1
        lappend s1_nets $n1
    }

    set s2_nets {}
    for {set j 0} {$j < $k_stage2} {incr j} {
        set b2 [odb::dbInst_create $block $inv5 "opt_${tag}_s2_${j}"]
        $b2 setLocation $rx $ry
        $b2 setPlacementStatus PLACED
        [$b2 findITerm "IN1"] connect [lindex $s1_nets [expr {$j * $n_s1 / $k_stage2}]]
        set n2 [odb::dbNet_create $block "opt_${tag}_s2n_${j}"]
        [$b2 findITerm "OUT1"] connect $n2
        lappend s2_nets $n2
    }

    set idx 0
    foreach sit $sorted_sinks {
        set grp [expr {$idx * $k_stage2 / $n_sinks}]
        $sit disconnect
        $sit connect [lindex $s2_nets $grp]
        incr idx
    }

    for {set j 0} {$j < $k_stage2} {incr j} {
        set sx 0; set sy 0; set cnt 0
        foreach sit [[lindex $s2_nets $j] getITerms] {
            if {[$sit isInputSignal]} {
                set sl [[$sit getInst] getLocation]
                incr sx [lindex $sl 0]
                incr sy [lindex $sl 1]
                incr cnt
            }
        }
        if {$cnt > 0} {
            set b2 [$block findInst "opt_${tag}_s2_${j}"]
            $b2 setLocation [expr {$sx / $cnt}] [expr {$sy / $cnt}]
        }
    }
}

# 1. Split high-fanout CTS roots (> 10 leaves) with even-parity INVR04 -> INVR05 stages
foreach root_name {"clkbuf_0_wclk" "clkbuf_0_rclk"} tag {"clkw" "clkr"} {
    set cr [$block findInst $root_name]
    if {$cr ne "NULL"} {
        set cnet [[$cr findITerm "OUT1"] getNet]
        set csinks 0
        foreach it [$cnet getITerms] { if {[$it isInputSignal]} { incr csinks } }
        if {$csinks > 10} {
            puts "CTS root splitter: $root_name drives $csinks sinks -> inserting balanced INVR04->6xINVR05."
            split_net_invr_tree $cnet $tag 6
        }
    }
}

# 2. Upsize X1 gates driving fanout >= 4 to PDK X2/X3/X4 drive equivalents
array set upsize_map {
    NND200 NND201
    NOR200 NOR201
    AND200 AND201
    OR2100 OR2101
    INVR00 INVR03
    INVR01 INVR04
}
foreach inst [$block getInsts] {
    set iname [$inst getName]
    if {[string match "clk*" $iname] || [string match "opt_*" $iname]} { continue }
    set mname [[$inst getMaster] getName]
    if {[info exists upsize_map($mname)]} {
        set out_it [$inst findITerm "OUT1"]
        if {$out_it ne "NULL" && [$out_it getNet] ne "NULL"} {
            set fo [expr {[llength [[$out_it getNet] getITerms]] - 1}]
            if {$fo >= 4} {
                $inst swapMaster [$db findMaster $upsize_map($mname)]
            }
        }
    }
}

# 3. Collect all non-clock signal nets before mutating DB, then buffer/split DRV violators
set orig_nets [list]
foreach dbnet [$block getNets] {
    if {[$dbnet isSpecial]} { continue }
    set nname [$dbnet getName]
    if {[string match "clk*" $nname] || [string match "opt_*" $nname] || $nname eq "wclk" || $nname eq "rclk"} { continue }
    lappend orig_nets $dbnet
}

set split_id 0
foreach dbnet $orig_nets {
    set drv ""; set sinks {}
    foreach it [$dbnet getITerms] {
        if {[$it isOutputSignal]} { set drv $it }
        if {[$it isInputSignal]} { lappend sinks $it }
    }
    set ns [llength $sinks]
    if {$drv eq "" || $ns < 2} { continue }
    set mname [[[$drv getInst] getMaster] getName]
    set flim 4
    set clim 0.080
    if {[string match "DF*" $mname] || [string match "*01" $mname]} { set flim 8; set clim 0.130 }
    if {[string match "INVR02" $mname]} { set flim 12; set clim 0.180 }
    if {[string match "INVR03" $mname]} { set flim 16; set clim 0.230 }
    if {[string match "INVR04" $mname]} { set flim 20; set clim 0.285 }
    if {[string match "INVR05" $mname]} { set flim 24; set clim 0.340 }

    set xmin 1e9; set xmax -1e9; set ymin 1e9; set ymax -1e9
    foreach it [$dbnet getITerms] {
        set p [[$it getInst] getLocation]
        set x [lindex $p 0]; set y [lindex $p 1]
        if {$x < $xmin} { set xmin $x }; if {$x > $xmax} { set xmax $x }
        if {$y < $ymin} { set ymin $y }; if {$y > $ymax} { set ymax $y }
    }
    set est_cap [expr {(($xmax - $xmin) + ($ymax - $ymin)) * 1e-3 * 6.2e-5 + $ns * 0.032}]
    if {$ns > $flim || $est_cap > $clim} {
        if {$ns <= 10 && $est_cap <= 0.26} {
            set k 1
        } else {
            set k [expr {max(int(ceil($est_cap / 0.20)), int(ceil(double($ns) / 8.0)))}]
            if {$k < 2} { set k 2 }
            if {$k > 10} { set k 10 }
        }
        incr split_id
        split_net_invr_tree $dbnet "n${split_id}" $k
    }
}
puts "Buffered/split $split_id nets with compact INVR03/INVR04->INVR05 stages."

# Legalize with 1-site left+right padding preserved for 2-metal pin access
set_placement_padding -global -left 1 -right 1
detailed_placement
estimate_parasitics -placement

# Repair any residual setup/hold timing without wire-repeater bloat
repair_timing -setup_margin 2.5 -hold_margin 0.5

set_placement_padding -global -left 1 -right 1
detailed_placement

filler_placement -prefix FILLER \
    [list "FILLER1" "FILLER2" "FILLER3" "FILLER4" "FILLER5" "FILLER6"]

add_global_connection -net VDD    -pin_pattern VDD    -power
add_global_connection -net GROUND -pin_pattern GROUND -ground
global_connect

write_db  $::env(DESIGN_DIR)/6_cts/$::env(DESIGN_NAME)_plcts.odb
write_def $::env(DESIGN_DIR)/6_cts/$::env(DESIGN_NAME)_plcts.def

puts "\[STAGE 5 DONE\]: CTS & Opt → 6_cts/$::env(DESIGN_NAME)_plcts.def"
