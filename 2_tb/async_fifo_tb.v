`timescale 1ns / 1ps

module async_fifo_tb;

    parameter DATA_WIDTH = 8;
    parameter ADDR_WIDTH = 4;
    localparam DEPTH = 1 << ADDR_WIDTH;

    // Write domain signals (100 MHz -> period 10ns)
    reg                  wclk;
    reg                  wrst_n;
    reg                  winc;
    reg [DATA_WIDTH-1:0] wdata;
    wire                 wfull;

    // Read domain signals (66.67 MHz -> period 15ns)
    reg                  rclk;
    reg                  rrst_n;
    reg                  rinc;
    wire [DATA_WIDTH-1:0] rdata;
    wire                 rempty;

    // Test tracking & waveform clarity signals
    integer errors = 0;
    integer writes = 0;
    integer reads  = 0;
    integer actual_writes = 0;
    integer actual_reads  = 0;
    reg [DATA_WIDTH-1:0] write_queue [0:1023];
    integer queue_wr_ptr = 0;
    integer queue_rd_ptr = 0;

    // Human-readable waveform status & handshake indicators
    reg  [8*20-1:0] tb_test_phase = "RESET               ";
    reg  [DATA_WIDTH-1:0] tb_expected_rdata = 8'h00;
    reg  [DATA_WIDTH-1:0] tb_last_rd_data   = 8'h00;
    reg                   tb_rd_match       = 1'b1;
    wire                  wr_accepted       = winc & ~wfull;
    wire                  rd_accepted       = rinc & ~rempty;
    wire                  rdata_valid       = ~rempty;
    wire [DATA_WIDTH-1:0] rdata_clean       = (!rempty) ? rdata : {DATA_WIDTH{1'b0}};
    wire [ADDR_WIDTH:0]   fifo_fill_count   = actual_writes - actual_reads;

    // Instantiate Unit Under Test (UUT)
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

    // Clock Generation
    // wclk: 100 MHz (5ns high, 5ns low)
    initial wclk = 0;
    always #5 wclk = ~wclk;

    // rclk: ~66.67 MHz (7.5ns high, 7.5ns low)
    initial rclk = 0;
    always #7.5 rclk = ~rclk;

    // Live hardware handshake counters for waveform fill-level monitoring
    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n)
            actual_writes <= 0;
        else if (winc && !wfull)
            actual_writes <= actual_writes + 1;
    end

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n)
            actual_reads <= 0;
        else if (rinc && !rempty)
            actual_reads <= actual_reads + 1;
    end

    // Write Task
    task do_write(input [DATA_WIDTH-1:0] data);
        begin
            @(posedge wclk);
            while (wfull) @(posedge wclk);
            winc  <= 1'b1;
            wdata <= data;
            write_queue[queue_wr_ptr] = data;
            queue_wr_ptr = queue_wr_ptr + 1;
            writes = writes + 1;
            @(posedge wclk);
            winc  <= 1'b0;
            wdata <= {DATA_WIDTH{1'b0}};
        end
    endtask

    // Read Task (FWFT: sample valid data, pulse rinc cleanly for 1 full rclk cycle)
    task do_read();
        reg [DATA_WIDTH-1:0] expected_data;
        begin
            expected_data = {DATA_WIDTH{1'b0}};
            @(posedge rclk);
            while (rempty) @(posedge rclk);
            expected_data = write_queue[queue_rd_ptr];
            queue_rd_ptr = queue_rd_ptr + 1;
            tb_expected_rdata <= expected_data;
            tb_last_rd_data   <= rdata;
            if (rdata !== expected_data) begin
                tb_rd_match <= 1'b0;
                $display("[ERROR] at %0t ps: Read data mismatch! Got 0x%02h, Expected 0x%02h", $time, rdata, expected_data);
                errors = errors + 1;
            end else begin
                tb_rd_match <= 1'b1;
                $display("[PASS] Read data 0x%02h verified correctly.", rdata);
            end
            rinc <= 1'b1;
            @(posedge rclk);
            rinc <= 1'b0;
            reads = reads + 1;
        end
    endtask

    integer i;

    initial begin
        $dumpfile("async_fifo.vcd");
        $dumpvars(0, async_fifo_tb);

        $display("==================================================");
        $display(" Starting Asynchronous FIFO Functional Verification");
        $display("==================================================");

        // Initialize signals cleanly
        tb_test_phase = "RESET               ";
        wrst_n = 0;
        rrst_n = 0;
        winc   = 0;
        rinc   = 0;
        wdata  = 0;

        // Apply reset for 30ns, then release synchronously
        #30;
        @(posedge wclk);
        wrst_n <= 1;
        @(posedge rclk);
        rrst_n <= 1;
        #20;

        // Verify initial conditions
        if (rempty !== 1'b1) begin
            $display("[ERROR] FIFO not empty after reset!");
            errors = errors + 1;
        end
        if (wfull !== 1'b0) begin
            $display("[ERROR] FIFO reports full after reset!");
            errors = errors + 1;
        end

        // Test 1: Write to Full
        tb_test_phase = "T1_WRITE_FULL       ";
        $display("\n--- Test 1: Writing until FIFO is full (Depth = %0d) ---", DEPTH);
        for (i = 0; i < DEPTH; i = i + 1) begin
            do_write(8'hA0 + i);
        end

        // Wait a few cycles for sync
        tb_test_phase = "T1_WAIT_SYNC_FULL   ";
        repeat (4) @(posedge wclk);
        if (wfull !== 1'b1) begin
            $display("[ERROR] Expected wfull = 1 after %0d writes, but wfull = %b", DEPTH, wfull);
            errors = errors + 1;
        end else begin
            $display("[PASS] FIFO full condition asserted successfully.");
        end

        // Test 2: Read to Empty
        tb_test_phase = "T2_READ_EMPTY       ";
        $display("\n--- Test 2: Reading until FIFO is empty ---");
        for (i = 0; i < DEPTH; i = i + 1) begin
            do_read();
        end

        // Wait for sync to settle
        tb_test_phase = "T2_WAIT_SYNC_EMPTY  ";
        repeat (4) @(posedge rclk);
        if (rempty !== 1'b1) begin
            $display("[ERROR] Expected rempty = 1 after reading all elements, but rempty = %b", rempty);
            errors = errors + 1;
        end else begin
            $display("[PASS] FIFO empty condition asserted successfully.");
        end

        // Test 3: Burst Concurrent Write & Read
        tb_test_phase = "T3_CONCURRENT_RW    ";
        $display("\n--- Test 3: Concurrent Asynchronous Write and Read ---");
        fork
            begin : write_process
                integer j;
                for (j = 0; j < 32; j = j + 1) begin
                    do_write(8'h10 + j);
                    #12; // asynchronous delay
                end
            end
            begin : read_process
                integer k;
                for (k = 0; k < 32; k = k + 1) begin
                    do_read();
                    #18; // asynchronous delay
                end
            end
        join

        #50;
        if (errors == 0 && writes > 0 && reads == writes && actual_writes == writes && actual_reads == reads) begin
            tb_test_phase = "DONE_ALL_PASS       ";
        end else begin
            tb_test_phase = "DONE_FAIL           ";
        end

        $display("\n==================================================");
        $display(" Verification Summary:");
        $display("   Total Writes : %0d (HW accepted: %0d)", writes, actual_writes);
        $display("   Total Reads  : %0d (HW accepted: %0d)", reads, actual_reads);
        $display("   Total Errors : %0d", errors);
        if (errors == 0 && writes > 0 && reads == writes && actual_writes == writes && actual_reads == reads) begin
            $display(" *** ALL TESTS PASSED SUCCESSFULLY! ***");
        end else begin
            $display(" *** TEST FAILED WITH %0d ERRORS ***", errors);
        end
        $display("==================================================");
        $finish;
    end

endmodule
