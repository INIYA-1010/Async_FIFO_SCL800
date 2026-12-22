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

    // Test tracking variables
    integer errors = 0;
    integer writes = 0;
    integer reads  = 0;
    reg [DATA_WIDTH-1:0] write_queue [0:1023];
    integer queue_wr_ptr = 0;
    integer queue_rd_ptr = 0;

    // Instantiate Unit Under Test (UUT)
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

    // Clock Generation
    // wclk: 100 MHz (5ns high, 5ns low)
    initial wclk = 0;
    always #5 wclk = ~wclk;

    // rclk: ~66.67 MHz (7.5ns high, 7.5ns low)
    initial rclk = 0;
    always #7.5 rclk = ~rclk;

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
            wdata <= {DATA_WIDTH{1'bx}};
        end
    endtask

    // Read Task (FWFT: sample data while valid, pulse rinc to advance)
    task do_read();
        reg [DATA_WIDTH-1:0] expected_data;
        begin
            @(posedge rclk);
            while (rempty) @(posedge rclk);
            expected_data = write_queue[queue_rd_ptr];
            queue_rd_ptr = queue_rd_ptr + 1;
            #1; // Hold time after rclk edge to inspect current output
            if (rdata !== expected_data) begin
                $display("[ERROR] at %0t ps: Read data mismatch! Got 0x%02h, Expected 0x%02h", $time, rdata, expected_data);
                errors = errors + 1;
            end else begin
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
        $display("==================================================");
        $display(" Starting SDF-Annotated FIFO Functional Verification");
        $display("==================================================");

        // Initialize signals
        wrst_n = 0;
        rrst_n = 0;
        winc   = 0;
        rinc   = 0;
        wdata  = 0;

        // Apply reset for 30ns
        #30;
        @(posedge wclk);
        wrst_n = 1;
        @(posedge rclk);
        rrst_n = 1;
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
        $display("\n--- Test 1: Writing until FIFO is full (Depth = %0d) ---", DEPTH);
        for (i = 0; i < DEPTH; i = i + 1) begin
            do_write(8'hA0 + i);
        end

        // Wait a few cycles for sync
        repeat (4) @(posedge wclk);
        if (wfull !== 1'b1) begin
            $display("[ERROR] Expected wfull = 1 after %0d writes, but wfull = %b", DEPTH, wfull);
            errors = errors + 1;
        end else begin
            $display("[PASS] FIFO full condition asserted successfully.");
        end

        // Test 2: Read to Empty
        $display("\n--- Test 2: Reading until FIFO is empty ---");
        for (i = 0; i < DEPTH; i = i + 1) begin
            do_read();
        end

        // Wait for sync to settle
        repeat (4) @(posedge rclk);
        if (rempty !== 1'b1) begin
            $display("[ERROR] Expected rempty = 1 after reading all elements, but rempty = %b", rempty);
            errors = errors + 1;
        end else begin
            $display("[PASS] FIFO empty condition asserted successfully.");
        end

        // Test 3: Burst Concurrent Write & Read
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
        $display("\n==================================================");
        $display(" Verification Summary:");
        $display("   Total Writes : %0d", writes);
        $display("   Total Reads  : %0d", reads);
        $display("   Total Errors : %0d", errors);
        if (errors == 0 && writes > 0 && reads == writes) begin
            $display(" *** ALL TESTS PASSED SUCCESSFULLY! ***");
        end else begin
            $display(" *** TEST FAILED WITH %0d ERRORS ***", errors);
        end
        $display("==================================================");
        $finish;
    end

endmodule
