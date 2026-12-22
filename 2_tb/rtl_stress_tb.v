`timescale 1ns / 1ps

module rtl_stress_tb;

    parameter DATA_WIDTH = 8;
    parameter ADDR_WIDTH = 4;

    reg                   wclk = 0;
    reg                   wrst_n = 0;
    reg                   winc = 0;
    reg  [DATA_WIDTH-1:0] wdata = 8'h00;
    wire                  wfull;

    reg                   rclk = 0;
    reg                   rrst_n = 0;
    reg                   rinc = 0;
    wire [DATA_WIDTH-1:0] rdata;
    wire                  rempty;

    async_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) uut (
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

    // 100 MHz wclk (10ns period), 66.67 MHz rclk (15ns period)
    always #5.0 wclk = ~wclk;
    always #7.5 rclk = ~rclk;

    reg [7:0] ref_q [0:4095];
    integer   ref_wr = 0;
    integer   ref_rd = 0;
    integer   errors = 0;
    integer   seed = 32'h1357_2468;

    task do_reset;
        begin
            winc = 0; rinc = 0; wdata = 8'h00;
            wrst_n = 0; rrst_n = 0;
            #35;
            @(posedge wclk); wrst_n <= 1'b1;
            @(posedge rclk); rrst_n <= 1'b1;
            #20;
            ref_wr = 0; ref_rd = 0;
            if (wfull !== 1'b0 || rempty !== 1'b1) begin
                $display("[ERROR] Reset flags wrong: wfull=%b rempty=%b", wfull, rempty);
                errors = errors + 1;
            end
        end
    endtask

    integer cyc;
    reg [7:0] exp_byte;

    // Write driver process
    always @(posedge wclk) begin
        if (wrst_n) begin
            if (winc && !wfull) begin
                ref_q[ref_wr] = wdata;
                ref_wr = ref_wr + 1;
            end
        end
    end

    // Read checker process (sample FWFT before posedge when rinc & ~rempty)
    always @(posedge rclk) begin
        if (rrst_n) begin
            if (rinc && !rempty) begin
                exp_byte = ref_q[ref_rd];
                ref_rd = ref_rd + 1;
                if (rdata !== exp_byte) begin
                    $display("[ERROR] t=%0t read mismatch: got=0x%02h exp=0x%02h (rd=%0d)", $time, rdata, exp_byte, ref_rd);
                    errors = errors + 1;
                end
            end
        end
    end

    initial begin
        do_reset();

        // Phase 1: Attempt over-write past full (20 attempts, only 16 accepted)
        for (cyc = 0; cyc < 20; cyc = cyc + 1) begin
            @(negedge wclk);
            winc  = 1'b1;
            wdata = 8'hA0 + cyc;
        end
        @(negedge wclk); winc = 1'b0; wdata = 8'h00;
        repeat (5) @(posedge wclk);
        if (wfull !== 1'b1 || ref_wr !== 16) begin
            $display("[ERROR] Phase 1 full overflow check failed: wfull=%b ref_wr=%0d", wfull, ref_wr);
            errors = errors + 1;
        end

        // Phase 2: Attempt over-read past empty (20 attempts, only 16 accepted)
        for (cyc = 0; cyc < 20; cyc = cyc + 1) begin
            @(negedge rclk);
            rinc = 1'b1;
        end
        @(negedge rclk); rinc = 1'b0;
        repeat (5) @(posedge rclk);
        if (rempty !== 1'b1 || ref_rd !== 16) begin
            $display("[ERROR] Phase 2 empty underflow check failed: rempty=%b ref_rd=%0d", rempty, ref_rd);
            errors = errors + 1;
        end

        // Phase 3: 500-cycle randomized concurrent write/read stress
        fork
            begin : w_rnd
                integer w_i;
                for (w_i = 0; w_i < 500; w_i = w_i + 1) begin
                    @(negedge wclk);
                    winc  = (($random(seed) & 3) != 0);
                    wdata = ($random(seed) & 8'hFF);
                end
                @(negedge wclk); winc = 1'b0; wdata = 8'h00;
            end
            begin : r_rnd
                integer r_i;
                for (r_i = 0; r_i < 350; r_i = r_i + 1) begin
                    @(negedge rclk);
                    rinc = (($random(seed) & 3) != 0);
                end
                @(negedge rclk); rinc = 1'b0;
            end
        join

        // Drain remaining items
        repeat (40) begin
            @(negedge rclk);
            rinc = !rempty;
        end
        @(negedge rclk); rinc = 1'b0;
        repeat (4) @(posedge rclk);
        if (ref_wr !== ref_rd || rempty !== 1'b1) begin
            $display("[ERROR] Drain mismatch: wr=%0d rd=%0d rempty=%b", ref_wr, ref_rd, rempty);
            errors = errors + 1;
        end

        // Phase 4: Mid-flight reset recovery
        @(negedge wclk); winc = 1'b1; wdata = 8'h55;
        @(negedge wclk); winc = 1'b0;
        repeat (4) @(posedge rclk);
        do_reset();

        $display("RTL_STRESS_SUMMARY: wr=%0d rd=%0d errors=%0d", ref_wr, ref_rd, errors);
        if (errors == 0)
            $display("RTL_STRESS_PASS");
        else
            $display("RTL_STRESS_FAIL");
        $finish;
    end

endmodule
