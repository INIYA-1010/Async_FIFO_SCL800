`timescale 1ns / 1ps

module tb_sdf_stress;

    localparam DEPTH = 16;

    reg        wclk;
    reg        wrst_n;
    reg        winc;
    reg  [7:0] wdata;
    wire       wfull;

    reg        rclk;
    reg        rrst_n;
    reg        rinc;
    wire [7:0] rdata;
    wire       rempty;

    async_fifo uut (
        .wclk   (wclk),
        .wrst_n (wrst_n),
        .winc   (winc),
        .wdata  (wdata),
        .wfull  (wfull),
        .rclk   (rclk),
        .rrst_n (rrst_n),
        .rinc   (rinc),
        .rdata  (rdata),
        .rempty (rempty)
    );

    initial begin
        $sdf_annotate("/labroot/OpenLane/Asyn_FIFO/8_signoff_timing_spef/async_fifo_rt.sdf", uut, , , "TYPICAL");
    end

    // WCLK = 10 ns (100 MHz), RCLK = 15 ns (66.67 MHz) with non-coincident 1.7 ns phase offset
    initial wclk = 1'b0;
    always #5.0 wclk = ~wclk;

    initial begin
        rclk = 1'b0;
        #1.7;
        forever #7.5 rclk = ~rclk;
    end

    reg [7:0] ref_q [0:2047];
    integer   wr_ptr = 0;
    integer   rd_ptr = 0;
    integer   errors = 0;
    integer   seed   = 32'hCAFE_1234;
    reg [7:0] exp_val;

    // Sample FWFT output just before posedge rclk and verify under overflow/underflow & mid-run reset
    always @(posedge rclk) begin
        if (rrst_n && rinc && !rempty) begin
            exp_val = ref_q[rd_ptr];
            if (rdata !== exp_val) begin
                $display("[SDF-ERR] t=%0t read mismatch got=%02h exp=%02h", $time, rdata, exp_val);
                errors = errors + 1;
            end
            rd_ptr = rd_ptr + 1;
        end
    end

    integer k;
    initial begin
        wrst_n = 1'b0;
        rrst_n = 1'b0;
        winc   = 1'b0;
        rinc   = 1'b0;
        wdata  = 8'h00;

        #35;
        @(negedge wclk) wrst_n = 1'b1;
        @(negedge rclk) rrst_n = 1'b1;
        repeat (4) @(posedge rclk);

        if (!rempty || wfull) begin
            $display("[SDF-ERR] Post-reset flags wrong: wfull=%b rempty=%b", wfull, rempty);
            errors = errors + 1;
        end

        // Phase 1: Back-to-back burst fill to FULL + overflow attempt with SDC +2.0ns late input arrival
        for (k = 0; k < DEPTH; k = k + 1) begin
            @(posedge wclk);
            #2.0;
            if (!wfull) begin
                winc  = 1'b1;
                wdata = $random(seed) & 8'hFF;
                ref_q[wr_ptr] = wdata;
                wr_ptr = wr_ptr + 1;
            end
        end
        @(posedge wclk); #0.3; winc = 1'b0; wdata = 8'h00; // fast hold-boundary deassert (0.3ns)
        repeat (4) @(posedge wclk);
        if (!wfull) begin
            $display("[SDF-ERR] Expected wfull=1 after 16 writes");
            errors = errors + 1;
        end

        // Attempt 3 overflow writes while wfull=1 (must be ignored)
        for (k = 0; k < 3; k = k + 1) begin
            @(posedge wclk); #2.0; winc = 1'b1; wdata = 8'hEE;
        end
        @(posedge wclk); #0.3; winc = 1'b0;

        // Phase 2: Back-to-back burst drain to EMPTY + underflow attempt
        for (k = 0; k < DEPTH; k = k + 1) begin
            @(posedge rclk); #2.0;
            if (!rempty) rinc = 1'b1;
        end
        @(posedge rclk); #0.3; rinc = 1'b0;
        repeat (4) @(posedge rclk);
        if (!rempty) begin
            $display("[SDF-ERR] Expected rempty=1 after 16 reads");
            errors = errors + 1;
        end

        // Attempt 3 underflow reads while rempty=1
        for (k = 0; k < 3; k = k + 1) begin
            @(posedge rclk); #2.0; rinc = 1'b1;
        end
        @(posedge rclk); #0.3; rinc = 1'b0;

        // Phase 3: Continuous randomized dual-clock concurrent traffic (200 cycles)
        fork
            begin : w_rnd
                integer i;
                for (i = 0; i < 160; i = i + 1) begin
                    @(posedge wclk);
                    #2.0;
                    if (!wfull && (($random(seed) & 3) != 0)) begin
                        winc  = 1'b1;
                        wdata = $random(seed) & 8'hFF;
                        ref_q[wr_ptr] = wdata;
                        wr_ptr = wr_ptr + 1;
                    end else begin
                        winc  = 1'b0;
                        wdata = 8'h55;
                    end
                end
                @(posedge wclk); #0.3; winc = 1'b0;
            end
            begin : r_rnd
                integer j;
                for (j = 0; j < 110; j = j + 1) begin
                    @(posedge rclk);
                    #2.0;
                    rinc = (!rempty && (($random(seed) & 1) == 0));
                end
                @(posedge rclk); #0.3; rinc = 1'b0;
            end
        join

        // Drain all remaining items cleanly
        begin : drain_blk
            integer guard;
            guard = 0;
            while (rd_ptr < wr_ptr && guard < 100) begin
                @(posedge rclk); #2.0;
                rinc = !rempty;
                guard = guard + 1;
            end
            @(posedge rclk); #0.3; rinc = 1'b0;
        end

        repeat (4) @(posedge rclk);
        if (!rempty || rd_ptr != wr_ptr) begin
            $display("[SDF-ERR] Drain incomplete rd=%0d wr=%0d rempty=%b", rd_ptr, wr_ptr, rempty);
            errors = errors + 1;
        end

        // Phase 4: Mid-flight async reset recovery test
        @(posedge wclk); #2.0; winc = 1'b1; wdata = 8'hA5;
        @(posedge wclk); #2.0; wdata = 8'h5A;
        @(posedge wclk); #0.3; winc = 1'b0;
        #12;
        wrst_n = 1'b0; rrst_n = 1'b0;
        #25;
        @(negedge wclk) wrst_n = 1'b1;
        @(negedge rclk) rrst_n = 1'b1;
        repeat (4) @(posedge rclk);
        if (!rempty || wfull) begin
            $display("[SDF-ERR] Mid-flight reset recovery failed: wfull=%b rempty=%b", wfull, rempty);
            errors = errors + 1;
        end

        // Verify post-reset clean write->read
        wr_ptr = 0; rd_ptr = 0;
        @(posedge wclk); #2.0; winc = 1'b1; wdata = 8'h3C; ref_q[0] = 8'h3C; wr_ptr = 1;
        @(posedge wclk); #0.3; winc = 1'b0;
        repeat (4) @(posedge rclk);
        @(posedge rclk); #2.0; rinc = 1'b1;
        @(posedge rclk); #0.3; rinc = 1'b0;
        repeat (2) @(posedge rclk);

        if (errors == 0 && rd_ptr == 1 && rempty)
            $display("SDF_STRESS_PASS: wr_postrst=%0d rd_postrst=%0d errors=0", wr_ptr, rd_ptr);
        else
            $display("SDF_STRESS_FAIL: errors=%0d rd=%0d wr=%0d", errors, rd_ptr, wr_ptr);
        $finish;
    end

endmodule
