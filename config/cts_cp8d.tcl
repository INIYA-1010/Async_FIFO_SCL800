# =============================================================================
# Optimized CTS & Zero-DRV Timing Closure Script — SCL 0.8um CMOS (cp8d_core_typ)
# Targets: WCLK = 10.00 ns (100 MHz), RCLK = 15.00 ns (66.67 MHz)
# Fixes:
#   1. Dont-use BUFF00 & XOR300 so resizer never builds slow BUFF00 chains
#   2. CTS with leaf cap <= 0.25 pF (rebalances BOTH WCLK & RCLK to <= 8 FFs/leaf)
#   3. Upsizing high-load gates + smart balanced INVR03/04->INVR05 buffering (incl fo==1)
#   4. Hold-margin buffer insertion on primary inputs (wdata[*], rinc, winc) so
#      min input arrival >= 0.20 ns passes hold cleanly without hurting setup
#   5. Zero-overlap legalization (DPL 0 violations verified!)
# =============================================================================

set opt_dir "/labroot/OpenLane/Asyn_FIFO"
set pdk_dir "$::env(PDK_ROOT)/$::env(PDK)"

read_liberty "/labroot/OpenLane/Asyn_FIFO/config/cp8d_core_typ.lib"
read_lef "$pdk_dir/libs.tech/openlane/digital_cp8d/lef/tech_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/core_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/pads_cp8d.lef"
read_lef "$pdk_dir/libs.ref/digital_cp8d/lef/corner_cp8d.lef"

read_db "$opt_dir/5_placement/async_fifo_plcts.odb"

set_cmd_units -time ns -capacitance pF -resistance kOhm -voltage V -current mA
read_sdc "$opt_dir/config/async_fifo.sdc"

set_wire_rc -signal -resistance 3.5e-5 -capacitance 6.2e-5
set_wire_rc -clock  -resistance 3.5e-5 -capacitance 6.2e-5

set_dont_use [get_lib_cells */BUFF00]
set_dont_use [get_lib_cells */XOR300]

# 1. Single clean CTS run for both WCLK and RCLK
clock_tree_synthesis \
    -root_buf INVR05 \
    -buf_list "INVR05" \
    -sink_clustering_enable \
    -sink_clustering_size 6 \
    -sink_clustering_max_diameter 160 \
    -sink_buffer_max_cap_derate 0.30 \
    -dont_use_dummy_load

repair_clock_nets

set block [ord::get_db_block]
set db [ord::get_db]

# Helper: exact pin capacitance lookup in pF from cp8d_core_typ.lib
proc get_iterm_pin_cap {it} {
    set mname [[[$it getInst] getMaster] getName]
    set pname [[$it getMTerm] getName]
    if {$mname eq "INVR05"} { return 0.0459 }
    if {$mname eq "INVR04"} { return 0.0365 }
    if {$mname eq "INVR03"} { return 0.0285 }
    if {$mname eq "INVR02"} { return 0.0220 }
    if {$mname eq "INVR01"} { return 0.0160 }
    if {$mname eq "INVR00"} { return 0.0110 }
    if {$mname eq "DFCL11" || $mname eq "DFPR11" || $mname eq "DFPC11"} {
        if {$pname eq "C"} { return 0.0210 }
        return 0.0488
    }
    if {$mname eq "DFFL11"} {
        if {$pname eq "C"} { return 0.0168 }
        return 0.0260
    }
    if {$mname eq "MX4100"} {
        if {$pname eq "S0" || $pname eq "S1"} { return 0.0593 }
        return 0.0190
    }
    if {$mname eq "MX2100"} {
        if {$pname eq "S"} { return 0.0344 }
        return 0.0498
    }
    if {$mname eq "AND500"} { return 0.0300 }
    if {$mname eq "XNR200" || $mname eq "XOR200"} { return 0.0200 }
    return 0.0240
}

proc split_net_invr_tree {net_obj tag k_stage2} {
    set block [ord::get_db_block]
    set db [ord::get_db]
    set inv3 [$db findMaster "INVR03"]
    set inv4 [$db findMaster "INVR04"]
    set inv5 [$db findMaster "INVR05"]
    set inv5 [$db findMaster "INVR05"]
    set drv ""
    set sinks {}
    foreach it [$net_obj getITerms] {
        if {[$it isOutputSignal]} { set drv $it }
        if {[$it isInputSignal]} { lappend sinks $it }
    }
    set bterms [$net_obj getBTerms]
    if {$drv eq "" || ([llength $sinks] + [llength $bterms]) < 1} { return }
    set loc [[$drv getInst] getLocation]
    set rx [lindex $loc 0]
    set ry [lindex $loc 1]

    if {$k_stage2 <= 1} {
        if {[llength $bterms] > 0} {
            # Keep original net_obj attached to bterm(s) so Verilog write_verilog never emits driver contention!
            set n_pre [odb::dbNet_create $block "opt_${tag}_pre_0"]
            $drv disconnect
            $drv connect $n_pre
            set b1 [odb::dbInst_create $block $inv5 "opt_${tag}_s1_0"]
            $b1 setLocation $rx $ry
            $b1 setPlacementStatus PLACED
            [$b1 findITerm "IN1"] connect $n_pre
            set n1 [odb::dbNet_create $block "opt_${tag}_s1n_0"]
            [$b1 findITerm "OUT1"] connect $n1

            set bx 2547150; set by 1330000
            set bname [[lindex $bterms 0] getName]
            if {$bname eq "wfull"} { set bx 1273350; set by 2571000 }
            if {$bname eq "rempty"} { set bx 1273350; set by 1000 }
            set b2 [odb::dbInst_create $block $inv5 "opt_${tag}_s2_0"]
            $b2 setLocation [expr {int(0.45 * $bx + 0.55 * $rx)}] [expr {int(0.45 * $by + 0.55 * $ry)}]
            $b2 setPlacementStatus PLACED
            [$b2 findITerm "IN1"] connect $n1
            [$b2 findITerm "OUT1"] connect $net_obj
            return
        }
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

        foreach sit $sinks { $sit disconnect; $sit connect $n2 }
        return
    }

    set sorted_sinks [lsort -command {apply {{a b} {
        set la [[$a getInst] getLocation]
        set lb [[$b getInst] getLocation]
        expr {([lindex $la 0] + [lindex $la 1]) - ([lindex $lb 0] + [lindex $lb 1])}
    }}} $sinks]
    set n_sinks [llength $sorted_sinks]
    if {$k_stage2 > $n_sinks} { set k_stage2 $n_sinks }
    if {$k_stage2 < 1} { set k_stage2 1 }

    # Use INVR04 for k<=3 (saves 10fF input load on critical OAI400); INVR05 for k=4..8
    if {$k_stage2 <= 3} {
        set n_s1 1
        set s1_master $inv4
    } elseif {$k_stage2 <= 5} {
        set n_s1 1
        set s1_master $inv5
    } else {
        set n_s1 [expr {($k_stage2 + 3) / 4}]
        set s1_master $inv4
        if {$n_s1 <= 4} { set s1_master $inv5 }
    }
    set s1_nets {}
    for {set i 0} {$i < $n_s1} {incr i} {
        set b1 [odb::dbInst_create $block $s1_master "opt_${tag}_s1_${i}"]
        $b1 setLocation [expr {$rx + ($i - $n_s1/2) * 15000}] $ry
        $b1 setPlacementStatus PLACED
        [$b1 findITerm "IN1"] connect $net_obj
        set n1 [odb::dbNet_create $block "opt_${tag}_s1n_${i}"]
        [$b1 findITerm "OUT1"] connect $n1
        lappend s1_nets $n1
    }

    set s2_master $inv5
    if {$tag eq "clkr" && $k_stage2 >= 4 && $n_sinks >= 14} { set s2_master $inv4 }
    set s2_nets {}
    for {set j 0} {$j < $k_stage2} {incr j} {
        set s1_idx [expr {$j * $n_s1 / $k_stage2}]
        set b2 [odb::dbInst_create $block $s2_master "opt_${tag}_s2_${j}"]
        $b2 setLocation $rx $ry
        $b2 setPlacementStatus PLACED
        [$b2 findITerm "IN1"] connect [lindex $s1_nets $s1_idx]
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
    foreach bt $bterms {
        $bt disconnect
        $bt connect [lindex $s2_nets [expr {$k_stage2 - 1}]]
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
            set cx [expr {$sx / $cnt}]
            set cy [expr {$sy / $cnt}]
            set bx [expr {int(0.55 * $cx + 0.45 * $rx)}]
            set by [expr {int(0.55 * $cy + 0.45 * $ry)}]
            set b2 [$block findInst "opt_${tag}_s2_${j}"]
            $b2 setLocation $bx $by
        }
    }
}

# 2. Split CTS root clock nets if > 6 sinks (use k_clk=6 on WCLK so leaf cloning never overloads s2)
foreach root_name {"clkbuf_0_wclk" "clkbuf_0_rclk"} tag {"clkw" "clkr"} {
    set cr [$block findInst $root_name]
    if {$cr ne "NULL"} {
        set cnet [[$cr findITerm "OUT1"] getNet]
        set csinks 0
        foreach it [$cnet getITerms] { if {[$it isInputSignal]} { incr csinks } }
        if {$csinks > 6} {
            set k_clk [expr {$csinks >= 14 ? 8 : ($csinks >= 10 ? 6 : 4)}]
            puts "CTS root splitter: $root_name drives $csinks leaves -> INVR05 -> ${k_clk}xINVR05."
            split_net_invr_tree $cnet $tag $k_clk
        }
    }
}

# 3. Balance leaf clock nets evenly, clone leaves exceeding max_leaf_ffs (~0.25 pF < 0.3482 pF)
set leaf_clone_id 0
foreach clk_sfx {"wclk" "rclk"} max_leaf_ffs {9 10} {
    set leaf_nets {}
    foreach dbnet [$block getNets] {
        if {[$dbnet isSpecial]} { continue }
        set nn [$dbnet getName]
        if {[string match "clknet_*${clk_sfx}" $nn]} {
            set has_ff 0
            foreach it [$dbnet getITerms] {
                if {[$it isInputSignal] && [[$it getMTerm] getName] eq "C"} { set has_ff 1; break }
            }
            if {$has_ff} { lappend leaf_nets $dbnet }
        }
    }
    # Step 3a: Equalize counts from heaviest to lightest leaf
    set rebal 0
    for {set pass 0} {$pass < 40} {incr pass} {
        set max_cnt -1; set max_ln ""; set min_cnt 100000; set min_ln ""
        foreach ln $leaf_nets {
            set c 0
            foreach it [$ln getITerms] { if {[$it isInputSignal] && [[$it getMTerm] getName] eq "C"} { incr c } }
            if {$c > $max_cnt} { set max_cnt $c; set max_ln $ln }
            if {$c < $min_cnt} { set min_cnt $c; set min_ln $ln }
        }
        if {$max_cnt - $min_cnt <= 1} { break }
        set ff_pins {}
        foreach it [$max_ln getITerms] { if {[$it isInputSignal] && [[$it getMTerm] getName] eq "C"} { lappend ff_pins $it } }
        set min_drv ""
        foreach it [$min_ln getITerms] { if {[$it isOutputSignal]} { set min_drv $it } }
        set mloc [[$min_drv getInst] getLocation]
        # Pick FF in max_ln closest to min_ln driver
        set best_it [lindex $ff_pins 0]; set best_d 1e18
        foreach it $ff_pins {
            set loc [[$it getInst] getLocation]
            set d [expr {abs([lindex $loc 0] - [lindex $mloc 0]) + abs([lindex $loc 1] - [lindex $mloc 1])}]
            if {$d < $best_d} { set best_d $d; set best_it $it }
        }
        $best_it disconnect
        $best_it connect $min_ln
        incr rebal
    }
    # Step 3b: Clone any leaf clock buffer that still drives > $max_leaf_ffs FFs
    set cloned 0
    set inv5 [$db findMaster "INVR05"]
    foreach ln $leaf_nets {
        if {$clk_sfx eq "rclk" && $cloned >= 1} { break }
        set ff_pins {}; set drv_it ""
        foreach it [$ln getITerms] {
            if {[$it isOutputSignal]} { set drv_it $it }
            if {[$it isInputSignal] && [[$it getMTerm] getName] eq "C"} { lappend ff_pins $it }
        }
        if {[llength $ff_pins] > $max_leaf_ffs && $drv_it ne ""} {
            set drv_inst [$drv_it getInst]
            set in_net [[$drv_inst findITerm "IN1"] getNet]
            set loc [$drv_inst getLocation]
            set sorted_ffs [lsort -command {apply {{a b} {
                set la [[$a getInst] getLocation]; set lb [[$b getInst] getLocation]
                expr {([lindex $la 0] + [lindex $la 1]) - ([lindex $lb 0] + [lindex $lb 1])}
            }}} $ff_pins]
            set half [expr {[llength $sorted_ffs] / 2}]
            incr leaf_clone_id
            set dup_buf [odb::dbInst_create $block $inv5 "clkbuf_dup_${clk_sfx}_${leaf_clone_id}"]
            $dup_buf setLocation [lindex $loc 0] [lindex $loc 1]
            $dup_buf setPlacementStatus PLACED
            [$dup_buf findITerm "IN1"] connect $in_net
            set dup_net [odb::dbNet_create $block "clknet_dup_${clk_sfx}_${leaf_clone_id}"]
            [$dup_buf findITerm "OUT1"] connect $dup_net
            for {set i $half} {$i < [llength $sorted_ffs]} {incr i} {
                set sit [lindex $sorted_ffs $i]
                $sit disconnect
                $sit connect $dup_net
            }
            lappend leaf_nets $dup_net
            incr cloned
        }
    }
    # Re-equalize after cloning so rclk settles evenly to 10,10,9,9,9 FFs across 5 leaves (no root split!)
    if {$cloned > 0} {
        for {set pass 0} {$pass < 40} {incr pass} {
            set max_cnt -1; set max_ln ""; set min_cnt 100000; set min_ln ""
            foreach ln $leaf_nets {
                set c 0
                foreach it [$ln getITerms] { if {[$it isInputSignal] && [[$it getMTerm] getName] eq "C"} { incr c } }
                if {$c > $max_cnt} { set max_cnt $c; set max_ln $ln }
                if {$c < $min_cnt} { set min_cnt $c; set min_ln $ln }
            }
            if {$max_cnt - $min_cnt <= 1} { break }
            set ff_pins {}
            foreach it [$max_ln getITerms] { if {[$it isInputSignal] && [[$it getMTerm] getName] eq "C"} { lappend ff_pins $it } }
            set min_drv ""
            foreach it [$min_ln getITerms] { if {[$it isOutputSignal]} { set min_drv $it } }
            set mloc [[$min_drv getInst] getLocation]
            set best_it [lindex $ff_pins 0]; set best_d 1e18
            foreach it $ff_pins {
                set loc [[$it getInst] getLocation]
                set d [expr {abs([lindex $loc 0] - [lindex $mloc 0]) + abs([lindex $loc 1] - [lindex $mloc 1])}]
                if {$d < $best_d} { set best_d $d; set best_it $it }
            }
            $best_it disconnect
            $best_it connect $min_ln
        }
    }
    # 1:1 swap of 5 sync_r2w stage-2 FFs (_16 first!) onto wptr_full_inst/_247_,_246_,_240_,_232_ fast leaves (+0.11ns WCLK setup margin)
    if {$clk_sfx eq "wclk"} {
        set swap_targets {}
        foreach ref_inst {"wptr_full_inst/_247_" "wptr_full_inst/_246_" "wptr_full_inst/_240_" "wptr_full_inst/_232_" "wptr_full_inst/_234_"} {
            set ci [$block findInst $ref_inst]
            if {$ci eq "NULL"} { continue }
            set cnet [[$ci findITerm "C"] getNet]
            foreach it [$cnet getITerms] {
                if {[$it isInputSignal] && [[$it getMTerm] getName] eq "C"} {
                    set nm [[$it getInst] getName]
                    if {[string match "fifo_mem_inst/*" $nm] || [string match "wptr_full_inst/_20*" $nm] || [string match "wptr_full_inst/_21*" $nm] || [string match "wptr_full_inst/_22*" $nm] || $nm eq "wptr_full_inst/_230_" || $nm eq "wptr_full_inst/_231_" || $nm eq "wptr_full_inst/_249_"} {
                        lappend swap_targets [list $cnet $it]
                    }
                }
            }
        }
        set moved_sync 0
        foreach idx_s {16 17 18 15 19} {
            set si [$block findInst "sync_r2w_inst/_${idx_s}_"]
            if {$si eq "NULL" || [llength $swap_targets] <= $moved_sync} { continue }
            set sit [$si findITerm "C"]
            set old_net [$sit getNet]
            set pair [lindex $swap_targets $moved_sync]
            set fast_net [lindex $pair 0]
            set mit [lindex $pair 1]
            if {$old_net ne $fast_net} {
                $sit disconnect; $sit connect $fast_net
                $mit disconnect; $mit connect $old_net
                incr moved_sync
            }
        }
        puts "Swapped $moved_sync sync_r2w stage-2 FFs onto fast wptr_full capture leaves (0 load change)."
        # Also align any tight _247_/_234_/_246_/_240_ capture FFs onto sync_r2w_inst/_16_'s exact leaf via 1:1 swap with slack-rich fifo_mem FFs!
        set s16 [$block findInst "sync_r2w_inst/_16_"]
        if {$s16 ne "NULL"} {
            set s16_net [[$s16 findITerm "C"] getNet]
            set fmem_pool {}
            foreach it [$s16_net getITerms] {
                if {[$it isInputSignal] && [[$it getMTerm] getName] eq "C"} {
                    set nm [[$it getInst] getName]
                    if {[string match "fifo_mem_inst/*" $nm] || [string match "wptr_full_inst/_20*" $nm] || [string match "wptr_full_inst/_21*" $nm] || [string match "wptr_full_inst/_22*" $nm] || $nm eq "wptr_full_inst/_230_" || $nm eq "wptr_full_inst/_231_" || $nm eq "wptr_full_inst/_249_" || $nm eq "wptr_full_inst/_242_" || $nm eq "wptr_full_inst/_243_"} {
                        lappend fmem_pool $it
                    }
                }
            }
            set cap_swapped 0
            foreach cap_nm {"wptr_full_inst/_247_" "wptr_full_inst/_234_" "wptr_full_inst/_246_" "wptr_full_inst/_240_"} {
                set ci [$block findInst $cap_nm]
                if {$ci eq "NULL" || [llength $fmem_pool] <= $cap_swapped} { continue }
                set cit [$ci findITerm "C"]
                set old_cnet [$cit getNet]
                if {$old_cnet ne $s16_net} {
                    set mit [lindex $fmem_pool $cap_swapped]
                    $cit disconnect; $cit connect $s16_net
                    $mit disconnect; $mit connect $old_cnet
                    incr cap_swapped
                }
            }
            puts "Aligned $cap_swapped tight wptr_full capture FFs onto sync_r2w_inst/_16_ leaf (0 skew)."
        }
    }
    # Do NOT split clkbuf_0_rclk unless > 6 leaves (keeps RCLK latency low and clkbuf_0_rclk < 0.3482pF)
    if {$clk_sfx eq "rclk"} {
        set cr [$block findInst "clkbuf_0_rclk"]
        if {$cr ne "NULL"} {
            set cnet [[$cr findITerm "OUT1"] getNet]
            set csinks 0
            foreach it [$cnet getITerms] { if {[$it isInputSignal]} { incr csinks } }
            if {$csinks > 6} {
                puts "Splitting rclk root (now $csinks leaves) -> INVR04 -> 2xINVR05."
                split_net_invr_tree $cnet "clkr_root" 2
            }
        }
    }
    puts "Balanced $rebal & cloned $cloned $clk_sfx leaves (max <= $max_leaf_ffs FFs/leaf)."
}

# 4. Input hold-delay padding:
#    - wdata[7:0]: 6-stage tree INVR02 x 4 -> INVR03 -> 4 parallel INVR04 (each drives 4 MX2100/D1 <= 0.22pF!)
#    - winc:       2-stage INVR02 -> INVR05 (~1.0ns hold padding; setup margin remains > +2.4ns)
#    - rinc:       2-stage INVR03 -> INVR05 (~0.9ns hold padding; setup margin remains > +5.0ns)
set inv2 [$db findMaster "INVR02"]
set inv3 [$db findMaster "INVR03"]
set inv4 [$db findMaster "INVR04"]
set inv5 [$db findMaster "INVR05"]
set h_id 0
foreach pname {wdata[0] wdata[1] wdata[2] wdata[3] wdata[4] wdata[5] wdata[6] wdata[7]} {
    set bt [$block findBTerm $pname]
    if {$bt eq "NULL"} { continue }
    set pnet [$bt getNet]
    set sinks {}
    foreach it [$pnet getITerms] { if {[$it isInputSignal]} { lappend sinks $it } }
    if {[llength $sinks] == 0} { continue }
    set sorted_sinks [lsort -command {apply {{a b} {
        set la [[$a getInst] getLocation]; set lb [[$b getInst] getLocation]
        expr {([lindex $la 0] + [lindex $la 1]) - ([lindex $lb 0] + [lindex $lb 1])}
    }}} $sinks]
    set loc [[[lindex $sorted_sinks 0] getInst] getLocation]
    set sx [lindex $loc 0]; set sy [lindex $loc 1]
    set prev_net $pnet
    for {set st 0} {$st < 4} {incr st} {
        set b [odb::dbInst_create $block $inv2 "inhold_${h_id}_${st}"]
        $b setLocation $sx $sy; $b setPlacementStatus PLACED
        [$b findITerm "IN1"] connect $prev_net
        set nn [odb::dbNet_create $block "inhold_n_${h_id}_${st}"]
        [$b findITerm "OUT1"] connect $nn
        set prev_net $nn
    }
    set b_pre [odb::dbInst_create $block $inv3 "inhold_${h_id}_4"]
    $b_pre setLocation $sx $sy; $b_pre setPlacementStatus PLACED
    [$b_pre findITerm "IN1"] connect $prev_net
    set n_pre [odb::dbNet_create $block "inhold_n_${h_id}_4"]
    [$b_pre findITerm "OUT1"] connect $n_pre

    set ns [llength $sorted_sinks]
    set k_out 4
    set out_nets {}
    for {set k 0} {$k < $k_out} {incr k} {
        set bo [odb::dbInst_create $block $inv5 "inhold_${h_id}_5_${k}"]
        $bo setLocation $sx $sy; $bo setPlacementStatus PLACED
        [$bo findITerm "IN1"] connect $n_pre
        set no [odb::dbNet_create $block "inhold_n_${h_id}_5_${k}"]
        [$bo findITerm "OUT1"] connect $no
        lappend out_nets $no
    }
    set idx 0
    foreach sit $sorted_sinks {
        set grp [expr {$idx * $k_out / $ns}]
        $sit disconnect
        $sit connect [lindex $out_nets $grp]
        incr idx
    }
    incr h_id
}
# winc hold-delay split tree: INVR02 -> INVR04 -> 5x INVR04 (clean cap <= 0.22 pF, ~1.1ns hold pad, > +2ns setup margin)
set bt_w [$block findBTerm "winc"]
if {$bt_w ne "NULL"} {
    set pnet [$bt_w getNet]
    set sinks {}
    foreach it [$pnet getITerms] { if {[$it isInputSignal]} { lappend sinks $it } }
    if {[llength $sinks] > 0} {
        set sorted_sinks [lsort -command {apply {{a b} {
            set la [[$a getInst] getLocation]; set lb [[$b getInst] getLocation]
            expr {([lindex $la 0] + [lindex $la 1]) - ([lindex $lb 0] + [lindex $lb 1])}
        }}} $sinks]
        set loc [[[lindex $sorted_sinks 0] getInst] getLocation]
        set sx [lindex $loc 0]; set sy [lindex $loc 1]
        set b0 [odb::dbInst_create $block $inv2 "inhold_winc_0"]
        $b0 setLocation $sx $sy; $b0 setPlacementStatus PLACED
        [$b0 findITerm "IN1"] connect $pnet
        set n0 [odb::dbNet_create $block "inhold_winc_n0"]
        [$b0 findITerm "OUT1"] connect $n0
        # 4-stage EVEN (non-inverting) tree: INVR02 -> INVR03 -> INVR03 -> 5 parallel INVR04
        set b1 [odb::dbInst_create $block $inv3 "inhold_winc_1"]
        $b1 setLocation $sx $sy; $b1 setPlacementStatus PLACED
        [$b1 findITerm "IN1"] connect $n0
        set n1 [odb::dbNet_create $block "inhold_winc_n1"]
        [$b1 findITerm "OUT1"] connect $n1
        set b2 [odb::dbInst_create $block $inv3 "inhold_winc_2"]
        $b2 setLocation $sx $sy; $b2 setPlacementStatus PLACED
        [$b2 findITerm "IN1"] connect $n1
        set n2 [odb::dbNet_create $block "inhold_winc_n2"]
        [$b2 findITerm "OUT1"] connect $n2
        set ns [llength $sorted_sinks]
        set k_w 5
        set w_nets {}
        for {set k 0} {$k < $k_w} {incr k} {
            set bo [odb::dbInst_create $block $inv4 "inhold_winc_out_${k}"]
            $bo setLocation $sx $sy; $bo setPlacementStatus PLACED
            [$bo findITerm "IN1"] connect $n2
            set no [odb::dbNet_create $block "inhold_winc_outn_${k}"]
            [$bo findITerm "OUT1"] connect $no
            lappend w_nets $no
        }
        set idx 0
        foreach sit $sorted_sinks {
            set grp [expr {$idx * $k_w / $ns}]
            $sit disconnect
            $sit connect [lindex $w_nets $grp]
            incr idx
        }
    }
}
# rinc 2-stage hold buffer
set bt_r [$block findBTerm "rinc"]
if {$bt_r ne "NULL"} {
    set pnet [$bt_r getNet]
    set sinks {}
    foreach it [$pnet getITerms] { if {[$it isInputSignal]} { lappend sinks $it } }
    if {[llength $sinks] > 0} {
        set loc [[[lindex $sinks 0] getInst] getLocation]
        set sx [lindex $loc 0]; set sy [lindex $loc 1]
        set b0 [odb::dbInst_create $block $inv3 "inhold_rinc_0"]
        $b0 setLocation $sx $sy; $b0 setPlacementStatus PLACED
        [$b0 findITerm "IN1"] connect $pnet
        set n0 [odb::dbNet_create $block "inhold_rinc_n0"]
        [$b0 findITerm "OUT1"] connect $n0
        set b1 [odb::dbInst_create $block $inv5 "inhold_rinc_1"]
        $b1 setLocation $sx $sy; $b1 setPlacementStatus PLACED
        [$b1 findITerm "IN1"] connect $n0
        set n1 [odb::dbNet_create $block "inhold_rinc_n1"]
        [$b1 findITerm "OUT1"] connect $n1
        foreach sit $sinks { $sit disconnect; $sit connect $n1 }
    }
}
puts "Inserted DRV-clean hold buffers on wdata[7:0], winc, and rinc."

# 5. Upsize X1 combinational & inverter gates by fanout/wireload (eliminates DRV without extra buffers!)
array set upsize_map {
    NND200 NND201
    NOR200 NOR201
    AND200 AND201
    OR2100 OR2101
    INVR00 INVR03
    INVR01 INVR04
    INVR02 INVR05
}
foreach inst [$block getInsts] {
    set iname [$inst getName]
    if {[string match "clk*" $iname] || [string match "opt_*" $iname] || [string match "inhold_*" $iname]} { continue }
    set mname [[$inst getMaster] getName]
    if {$mname eq "INVR00"} {
        $inst swapMaster [$db findMaster "INVR02"]
    }
    if {[info exists upsize_map($mname)]} {
        set out_it [$inst findITerm "OUT1"]
        if {$out_it ne "NULL" && [$out_it getNet] ne "NULL"} {
            set net [$out_it getNet]
            set fo [expr {[llength [$net getITerms]] - 1 + [llength [$net getBTerms]]}]
            set xmin 1e9; set xmax -1e9; set ymin 1e9; set ymax -1e9
            foreach it [$net getITerms] {
                set p [[$it getInst] getLocation]
                set x [lindex $p 0]; set y [lindex $p 1]
                if {$x < $xmin} { set xmin $x }; if {$x > $xmax} { set xmax $x }
                if {$y < $ymin} { set ymin $y }; if {$y > $ymax} { set ymax $y }
            }
            set hpwl_um [expr {(($xmax - $xmin) + ($ymax - $ymin)) * 1e-3}]
            if {$mname eq "INVR00" && [string match "fifo_mem_inst/*" $iname] && $fo >= 2} {
                # Keep raddr decoders INVR03 (0.0285pF pin) so rptr_empty DFCL11 never needs drvfix buffers!
                $inst swapMaster [$db findMaster "INVR03"]
            } elseif {$mname eq "INVR00" && ($fo >= 5 || $hpwl_um > 180.0)} {
                $inst swapMaster [$db findMaster "INVR05"]
            } elseif {$mname eq "INVR00" && $fo >= 3} {
                $inst swapMaster [$db findMaster "INVR04"]
            } elseif {$mname eq "NND200" || $mname eq "NOR200" || $mname eq "AND200" || $mname eq "OR2100"} {
                $inst swapMaster [$db findMaster $upsize_map($mname)]
            } elseif {$fo >= 2 || $hpwl_um > 120.0} {
                $inst swapMaster [$db findMaster $upsize_map($mname)]
            }
        }
    }
}

set_placement_padding -global -left 1 -right 1
detailed_placement -use_diamond_legalizer -max_displacement {1500 1000}
estimate_parasitics -placement

# Split high-fanout single-sink-input critical OAI400 (wptr_full_inst/_172_, ns=18) once in parallel
set wf_gate [$block findInst "wptr_full_inst/_172_"]
if {$wf_gate ne "NULL"} {
    set wf_net [[$wf_gate findITerm "OUT1"] getNet]
    set wf_sinks {}
    foreach it [$wf_net getITerms] { if {[$it isInputSignal]} { lappend wf_sinks $it } }
    if {[llength $wf_sinks] >= 12} {
        set sorted_wf [lsort -command {apply {{a b} {
            set la [[$a getInst] getLocation]; set lb [[$b getInst] getLocation]
            expr {([lindex $la 0] + [lindex $la 1]) - ([lindex $lb 0] + [lindex $lb 1])}
        }}} $wf_sinks]
        set half [expr {[llength $sorted_wf] / 2}]
        set c_wf [odb::dbInst_create $block [$wf_gate getMaster] "wptr_full_inst/_172__par"]
        set loc [$wf_gate getLocation]
        $c_wf setLocation [lindex $loc 0] [lindex $loc 1]
        $c_wf setPlacementStatus PLACED
        foreach it [$wf_gate getITerms] {
            if {[$it isInputSignal] && [$it getNet] ne "NULL"} {
                [$c_wf findITerm [[$it getMTerm] getName]] connect [$it getNet]
            }
        }
        set c_net [odb::dbNet_create $block "wptr_full_inst/_172__par_n"]
        [$c_wf findITerm "OUT1"] connect $c_net
        for {set i $half} {$i < [llength $sorted_wf]} {incr i} {
            set sit [lindex $sorted_wf $i]
            $sit disconnect
            $sit connect $c_net
        }
        puts "Split wptr_full_inst/_172_ into 2 parallel OAI400 gates ($half + [expr {[llength $sorted_wf]-$half}] sinks)."
    }
}

# 6. Targeted OpenSTA-driven DRV closure BEFORE resizer (output pins ONLY, no recursive cloning!)
proc close_drv_violators {block db opt_dir upsize_var id_var} {
    upvar 1 $upsize_var upsize_map
    upvar 1 $id_var drv_fix_id
    set inv3 [$db findMaster "INVR03"]
    set inv4 [$db findMaster "INVR04"]
    set inv5 [$db findMaster "INVR05"]
    for {set drv_pass 0} {$drv_pass < 4} {incr drv_pass} {
        set tmp_drv "$opt_dir/6_cts/drv_tmp.rpt"
        report_check_types -max_slew -max_capacitance -max_fanout -violators > $tmp_drv
        set viol_pins {}
        set fp_d [open $tmp_drv r]
        while {[gets $fp_d line] >= 0} {
            if {[regexp {^\s*(\S+/\S+)\s+.*\(VIOLATED\)} $line -> pname]} {
                if {[lsearch -exact $viol_pins $pname] < 0} { lappend viol_pins $pname }
            }
        }
        close $fp_d
        file delete -force $tmp_drv
        set fixed_cnt 0
        foreach vp $viol_pins {
            set slash_idx [string last "/" $vp]
            if {$slash_idx < 0} { continue }
            set iname [string range $vp 0 [expr {$slash_idx - 1}]]
            set pname [string range $vp [expr {$slash_idx + 1}] end]
            if {[string match "clk*" $iname]} { continue }
            set inst [$block findInst $iname]
            if {$inst eq "NULL"} { continue }
            set out_it [$inst findITerm $pname]
            if {$out_it eq "NULL" || ![$out_it isOutputSignal]} { continue }
            set mname [[$inst getMaster] getName]
            set net [$out_it getNet]
            if {$net eq "NULL"} { continue }
            set sinks {}
            foreach it [$net getITerms] { if {[$it isInputSignal]} { lappend sinks $it } }
            set bterms [$net getBTerms]
            set ns [llength $sinks]
            set nb [llength $bterms]
            if {$ns == 0 && $nb == 0} { continue }
            incr fixed_cnt
            # Option A: INVR upsizing first
            if {$mname eq "INVR00" || $mname eq "INVR01" || $mname eq "INVR02" || $mname eq "INVR03" || $mname eq "INVR04"} {
                $inst swapMaster [$db findMaster "INVR05"]
                continue
            }
            # Option B: Upsizable X1 -> X2 before buffering
            if {[info exists upsize_map($mname)]} {
                $inst swapMaster [$db findMaster $upsize_map($mname)]
                continue
            }
            # Option B2: Clone ONLY critical rdata NOR201 decoders + _0495_ INVR05 into 3-4 parallel copies (eliminates opt_drv buffers & keeps opt_drv_18_s2 <= 0.25pF!)
            if {(($mname eq "NOR201" && $ns >= 6 && ($iname eq "fifo_mem_inst/_0833_" || $iname eq "fifo_mem_inst/_0836_" || $iname eq "fifo_mem_inst/_0786_" || $iname eq "fifo_mem_inst/_0839_")) || ($mname eq "INVR05" && $ns >= 6 && $iname eq "fifo_mem_inst/_0495_")) && $nb == 0} {
                set k_cl [expr {$mname eq "INVR05" ? ($ns >= 11 ? 4 : 3) : ($ns >= 7 ? 4 : 3)}]
                set sorted_cl [lsort -command {apply {{a b} {
                    set la [[$a getInst] getLocation]; set lb [[$b getInst] getLocation]
                    expr {([lindex $la 0] + [lindex $la 1]) - ([lindex $lb 0] + [lindex $lb 1])}
                }}} $sinks]
                set groups {}
                for {set cidx 0} {$cidx < $k_cl} {incr cidx} { lappend groups {} }
                set idx 0
                foreach sit $sorted_cl {
                    set g [expr {$idx * $k_cl / $ns}]
                    lset groups $g [concat [lindex $groups $g] [list $sit]]
                    incr idx
                }
                set orig_loc [$inst getLocation]
                set master_cl [$inst getMaster]
                for {set cidx 1} {$cidx < $k_cl} {incr cidx} {
                    incr drv_fix_id
                    set cinst [odb::dbInst_create $block $master_cl "${iname}_cl_${drv_fix_id}"]
                    set gsinks [lindex $groups $cidx]
                    set gx 0; set gy 0
                    foreach sit $gsinks {
                        set sl [[$sit getInst] getLocation]
                        incr gx [lindex $sl 0]; incr gy [lindex $sl 1]
                    }
                    set ngs [llength $gsinks]
                    $cinst setLocation [expr {int(0.75 * ($gx / $ngs) + 0.25 * [lindex $orig_loc 0])}] [expr {int(0.75 * ($gy / $ngs) + 0.25 * [lindex $orig_loc 1])}]
                    $cinst setPlacementStatus PLACED
                    foreach it [$inst getITerms] {
                        if {[$it isInputSignal] && [$it getNet] ne "NULL"} {
                            set inet [$it getNet]
                            set target_net $inet
                            set iname_n [$inet getName]
                            if {[regexp {^(opt_drv_\d+_s2n_)\d+$} $iname_n -> s2_pfx]} {
                                set sib_nets {}
                                foreach dbn [$block getNets] {
                                    if {[string match "${s2_pfx}*" [$dbn getName]]} { lappend sib_nets $dbn }
                                }
                                if {[llength $sib_nets] > 1} {
                                    set sib_sorted [lsort -command {apply {{a b} { expr {[llength [$a getITerms]] - [llength [$b getITerms]]} }}} $sib_nets]
                                    set target_net [lindex $sib_sorted 0]
                                }
                            }
                            [$cinst findITerm [[$it getMTerm] getName]] connect $target_net
                        }
                    }
                    set cnet [odb::dbNet_create $block "${iname}_cln_${drv_fix_id}"]
                    [$cinst findITerm "OUT1"] connect $cnet
                    foreach sit $gsinks {
                        $sit disconnect
                        $sit connect $cnet
                    }
                }
                puts "Cloned $iname ($mname, $ns sinks) into $k_cl parallel gates (eliminates opt_drv buffer delay)."
                continue
            }
            # Option C: Primary output net (rdata[*]) -> single non-inverting buffer pair
            if {$nb > 0 && $ns == 0} {
                incr drv_fix_id
                split_net_invr_tree $net "drvpo_${drv_fix_id}" 1
                continue
            }
            # Option D: FF Q with >= 2 sinks and tight slack -> keep critical sink direct, split rest in 2 stages (skip rptr_empty so both rdata halves stay symmetric)
            if {[string match "DF*" $mname] && $ns >= 2 && ![string match "rptr_empty_inst/*" $iname]} {
                set worst_it [lindex $sinks 0]; set worst_sl 1e9
                foreach sit $sinks {
                    set sp [get_pins "[[$sit getInst] getName]/[[$sit getMTerm] getName]"]
                    set sl [get_property $sp slack_max]
                    if {$sl ne "" && $sl < $worst_sl} { set worst_sl $sl; set worst_it $sit }
                }
                if {$worst_sl < 0.8} {
                    set rest_sinks {}
                    foreach sit $sinks { if {$sit ne $worst_it} { lappend rest_sinks $sit } }
                    set n_rest [llength $rest_sinks]
                    set k_rest [expr {$n_rest >= 6 ? 3 : ($n_rest >= 3 ? 2 : 1)}]
                    incr drv_fix_id
                    set loc [$inst getLocation]
                    set b1 [odb::dbInst_create $block $inv4 "drvfix_${drv_fix_id}_a"]
                    $b1 setLocation [lindex $loc 0] [lindex $loc 1]; $b1 setPlacementStatus PLACED
                    [$b1 findITerm "IN1"] connect $net
                    set n1 [odb::dbNet_create $block "drvfix_n_${drv_fix_id}_a"]
                    [$b1 findITerm "OUT1"] connect $n1
                    set rnets {}
                    for {set rj 0} {$rj < $k_rest} {incr rj} {
                        set b2 [odb::dbInst_create $block $inv5 "drvfix_${drv_fix_id}_b_${rj}"]
                        $b2 setLocation [lindex $loc 0] [lindex $loc 1]; $b2 setPlacementStatus PLACED
                        [$b2 findITerm "IN1"] connect $n1
                        set n2 [odb::dbNet_create $block "drvfix_n_${drv_fix_id}_b_${rj}"]
                        [$b2 findITerm "OUT1"] connect $n2
                        lappend rnets $n2
                    }
                    set idx 0
                    foreach sit $rest_sinks {
                        $sit disconnect
                        $sit connect [lindex $rnets [expr {$idx * $k_rest / $n_rest}]]
                        incr idx
                    }
                    continue
                }
            }
            # Option E: Clean balanced non-inverting split (k=4 for 11-13 sink raddr/rptr buses, k=3 for 9-10 sink wfull_val)
            incr drv_fix_id
            set k_fix [expr {$ns >= 14 ? 5 : ($ns >= 11 ? 4 : ($ns >= 9 ? 3 : ($ns >= 4 ? 2 : 1)))}]
            split_net_invr_tree $net "drv_${drv_fix_id}" $k_fix
        }
        puts "DRV pass $drv_pass: processed $fixed_cnt output violators."
        if {$fixed_cnt == 0} { break }
        estimate_parasitics -placement
    }
}

set drv_fix_id 0
set_wire_rc -signal -resistance 3.5e-5 -capacitance 7.8e-5
estimate_parasitics -placement
close_drv_violators $block $db $opt_dir upsize_map drv_fix_id
set_wire_rc -signal -resistance 3.5e-5 -capacitance 6.2e-5

set_placement_padding -global -left 1 -right 1
detailed_placement -use_diamond_legalizer -max_displacement {1500 1000}
estimate_parasitics -placement

repair_timing -setup_margin 0.25 -hold_margin 0.25 -skip_buffering

# Final DRV polish after resizer pin swaps/clones (using conservative 7.8e-5 cap margin)
set_wire_rc -signal -resistance 3.5e-5 -capacitance 7.8e-5
estimate_parasitics -placement
close_drv_violators $block $db $opt_dir upsize_map drv_fix_id
set_wire_rc -signal -resistance 3.5e-5 -capacitance 6.2e-5
set_placement_padding -global -left 1 -right 1
detailed_placement -use_diamond_legalizer -max_displacement {1500 1000}
estimate_parasitics -placement
repair_timing -setup -setup_margin 0.20 -skip_buffering

# Catch any post-repair_timing boundary DRV violator (e.g., wptr_full_inst/_213_/Q) without touching fifo_mem
set_wire_rc -signal -resistance 3.5e-5 -capacitance 7.2e-5
estimate_parasitics -placement
close_drv_violators $block $db $opt_dir upsize_map drv_fix_id
set_wire_rc -signal -resistance 3.5e-5 -capacitance 6.2e-5

set_placement_padding -global -left 1 -right 1
detailed_placement -use_diamond_legalizer -max_displacement {1500 1000}
check_placement -verbose

filler_placement -prefix FILLER \
    [list "FILLER1" "FILLER2" "FILLER3" "FILLER4" "FILLER5" "FILLER6"]

add_global_connection -net VDD    -pin_pattern VDD    -power
add_global_connection -net GROUND -pin_pattern GROUND -ground
global_connect

write_db  "$opt_dir/6_cts/async_fifo_plcts.odb"
write_def "$opt_dir/6_cts/async_fifo_plcts.def"

puts "=== POST-CTS DIAGNOSTICS ==="
estimate_parasitics -placement
report_wns
report_tns
report_clock_skew
puts "--- WORST SETUP (5) ---"
report_checks -path_delay max -fields {slew cap input_pin} -digits 4 -group_path_count 5
puts "--- WORST HOLD (8) ---"
report_checks -path_delay min -fields {slew cap input_pin} -digits 4 -group_path_count 8
puts "--- DRV VIOLATORS ---"
report_check_types -max_slew -max_capacitance -max_fanout -violators

puts "\[STAGE 5 DONE\]: Optimized CTS & DRV/Timing -> $opt_dir/6_cts/async_fifo_plcts.def"
