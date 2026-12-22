`timescale 1ns / 1ps

// =============================================================================
// Optimized Asynchronous FIFO Top-Level Module (Dual Clock, Cummins Architecture)
// Target: SCL 0.8um CMOS Process (scl_cp8d) — WCLK = 10 ns (100 MHz), RCLK = 15 ns (66.67 MHz)
// Optimizations (cycle-accurate & CDC-equivalent):
//   1. Speculative +1 binary/Gray pointer pre-registration (wbin_p1, wptr_p1, rbin_p1, rptr_p1)
//      decouples winc/wfull & rinc/rempty from the incrementer carry chain.
//   2. Parallel full/empty equality comparators selected at the final mux stage.
//   3. Control/address register replication:
//      - wfull (port), wfull_ctrl (w_en feedback), wfull_mem[3:0] (4 memory banks)
//      - waddr_b0[3:0], waddr_b1[3:0] (splits 16-entry write decode load in half)
//      - raddr_b0..raddr_b3[3:0] (each drives 2 bits of rdata[7:0], 4x lower fanout)
// =============================================================================

module async_fifo #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 4
)(
    // Write Domain
    input  wire                  wclk,
    input  wire                  wrst_n,
    input  wire                  winc,
    input  wire [DATA_WIDTH-1:0] wdata,
    output wire                  wfull,

    // Read Domain
    input  wire                  rclk,
    input  wire                  rrst_n,
    input  wire                  rinc,
    output wire [DATA_WIDTH-1:0] rdata,
    output wire                  rempty
);

    wire [ADDR_WIDTH-1:0] raddr_b0;
    wire [ADDR_WIDTH-1:0] raddr_b1;
    wire [ADDR_WIDTH-1:0] raddr_b2;
    wire [ADDR_WIDTH-1:0] raddr_b3;
    wire [ADDR_WIDTH:0]   wptr;
    wire [ADDR_WIDTH:0]   rptr;
    wire [ADDR_WIDTH:0]   wq2_rptr;
    wire [ADDR_WIDTH:0]   rq2_wptr;
    wire [15:0]           wfull_mem;
    wire [15:0]           waddr_1hot;

    // 2-Stage Synchronizer: Read Pointer -> Write Clock Domain
    sync_2ff #(.WIDTH(ADDR_WIDTH + 1)) sync_r2w_inst (
        .clk   (wclk),
        .rst_n (wrst_n),
        .din   (rptr),
        .dout  (wq2_rptr)
    );

    // 2-Stage Synchronizer: Write Pointer -> Read Clock Domain
    sync_2ff #(.WIDTH(ADDR_WIDTH + 1)) sync_w2r_inst (
        .clk   (rclk),
        .rst_n (rrst_n),
        .din   (wptr),
        .dout  (rq2_wptr)
    );

    // Read Pointer and Empty Flag Generation
    rptr_empty #(.ADDR_WIDTH(ADDR_WIDTH)) rptr_empty_inst (
        .rclk     (rclk),
        .rrst_n   (rrst_n),
        .rinc     (rinc),
        .rq2_wptr (rq2_wptr),
        .rempty   (rempty),
        .raddr_b0 (raddr_b0),
        .raddr_b1 (raddr_b1),
        .raddr_b2 (raddr_b2),
        .raddr_b3 (raddr_b3),
        .rptr     (rptr)
    );

    // Write Pointer and Full Flag Generation
    wptr_full #(.ADDR_WIDTH(ADDR_WIDTH)) wptr_full_inst (
        .wclk       (wclk),
        .wrst_n     (wrst_n),
        .winc       (winc),
        .wq2_rptr   (wq2_rptr),
        .wfull      (wfull),
        .wfull_mem  (wfull_mem),
        .waddr_1hot (waddr_1hot),
        .wptr       (wptr)
    );

    // Dual-Port Storage Memory (one-hot write-enables & read-address isolation)
    fifo_mem #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) fifo_mem_inst (
        .wclk       (wclk),
        .winc       (winc),
        .wfull_mem  (wfull_mem),
        .waddr_1hot (waddr_1hot),
        .wdata      (wdata),
        .raddr_b0   (raddr_b0),
        .raddr_b1   (raddr_b1),
        .raddr_b2   (raddr_b2),
        .raddr_b3   (raddr_b3),
        .rdata      (rdata)
    );

endmodule


// =============================================================================
// Multi-bit 2-Stage Flip-Flop Synchronizer for CDC
// =============================================================================
module sync_2ff #(
    parameter WIDTH = 5
)(
    input  wire             clk,
    input  wire             rst_n,
    input  wire [WIDTH-1:0] din,
    output reg  [WIDTH-1:0] dout
);

    reg [WIDTH-1:0] stage1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stage1 <= {WIDTH{1'b0}};
            dout   <= {WIDTH{1'b0}};
        end else begin
            stage1 <= din;
            dout   <= stage1;
        end
    end

endmodule


// =============================================================================
// Read Pointer and Empty Flag Generation (Parallel Speculative Lookahead)
// =============================================================================
module rptr_empty #(
    parameter ADDR_WIDTH = 4
)(
    input  wire                  rclk,
    input  wire                  rrst_n,
    input  wire                  rinc,
    input  wire [ADDR_WIDTH:0]   rq2_wptr,
    output reg                   rempty,
    (* keep = 1 *) output reg  [ADDR_WIDTH-1:0] raddr_b0,
    (* keep = 1 *) output reg  [ADDR_WIDTH-1:0] raddr_b1,
    (* keep = 1 *) output reg  [ADDR_WIDTH-1:0] raddr_b2,
    (* keep = 1 *) output reg  [ADDR_WIDTH-1:0] raddr_b3,
    output reg  [ADDR_WIDTH:0]   rptr
);

    localparam [ADDR_WIDTH:0] ONE_PTR  = {{ADDR_WIDTH{1'b0}}, 1'b1};
    localparam [ADDR_WIDTH:0] ZERO_PTR = {(ADDR_WIDTH+1){1'b0}};

    (* keep = 1 *) reg                  rempty_ctrl;
    reg  [ADDR_WIDTH:0]  rbin;
    reg  [ADDR_WIDTH:0]  rbin_p1;
    reg  [ADDR_WIDTH:0]  rptr_p1;

    wire                 r_en;
    wire [ADDR_WIDTH:0]  rbin_p2;
    wire [ADDR_WIDTH:0]  rgray_p2;
    wire [ADDR_WIDTH:0]  rbin_next;
    wire [ADDR_WIDTH:0]  rptr_next;
    wire [ADDR_WIDTH:0]  rbin_p1_next;
    wire [ADDR_WIDTH:0]  rptr_p1_next;
    wire                 rempty_no_inc;
    wire                 rempty_on_inc;
    wire                 rempty_val;

    assign r_en = rinc & ~rempty_ctrl;

    // Speculative +2 value computed in parallel from registered rbin_p1
    // Explicit parallel carry-lookahead Gray(rbin_p1 + 1) reduces critical depth
    assign rbin_p2  = rbin_p1 + ONE_PTR;
    assign rgray_p2[0] = ~rbin_p1[1];
    assign rgray_p2[1] = (rbin_p1[1] ^ rbin_p1[2]) ^ (~rbin_p1[1] & rbin_p1[0]);
    assign rgray_p2[2] = (rbin_p1[2] ^ rbin_p1[3]) ^ (~rbin_p1[2] & rbin_p1[1] & rbin_p1[0]);
    assign rgray_p2[3] = (rbin_p1[3] ^ rbin_p1[4]) ^ (~rbin_p1[3] & rbin_p1[2] & rbin_p1[1] & rbin_p1[0]);
    assign rgray_p2[4] =  rbin_p1[4]               ^ ( rbin_p1[3] & rbin_p1[2] & rbin_p1[1] & rbin_p1[0]);

    assign rbin_next    = r_en ? rbin_p1  : rbin;
    assign rptr_next    = r_en ? rptr_p1  : rptr;
    assign rbin_p1_next = r_en ? rbin_p2  : rbin_p1;
    assign rptr_p1_next = r_en ? rgray_p2 : rptr_p1;

    assign rempty_no_inc = (rptr    == rq2_wptr);
    assign rempty_on_inc = (rptr_p1 == rq2_wptr);
    assign rempty_val    = r_en ? rempty_on_inc : rempty_no_inc;

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rbin        <= ZERO_PTR;
            rbin_p1     <= ONE_PTR;
            rptr        <= ZERO_PTR;
            rptr_p1     <= ONE_PTR;
            rempty      <= 1'b1;
            rempty_ctrl <= 1'b1;
            raddr_b0    <= {ADDR_WIDTH{1'b0}};
            raddr_b1    <= {ADDR_WIDTH{1'b0}};
            raddr_b2    <= {ADDR_WIDTH{1'b0}};
            raddr_b3    <= {ADDR_WIDTH{1'b0}};
        end else begin
            rbin        <= rbin_next;
            rbin_p1     <= rbin_p1_next;
            rptr        <= rptr_next;
            rptr_p1     <= rptr_p1_next;
            rempty      <= rempty_val;
            rempty_ctrl <= rempty_val;
            raddr_b0    <= rbin_next[ADDR_WIDTH-1:0];
            raddr_b1    <= rbin_next[ADDR_WIDTH-1:0];
            raddr_b2    <= rbin_next[ADDR_WIDTH-1:0];
            raddr_b3    <= rbin_next[ADDR_WIDTH-1:0];
        end
    end

endmodule


// =============================================================================
// Write Pointer and Full Flag Generation (Parallel Speculative Lookahead)
// =============================================================================
module wptr_full #(
    parameter ADDR_WIDTH = 4
)(
    input  wire                  wclk,
    input  wire                  wrst_n,
    input  wire                  winc,
    input  wire [ADDR_WIDTH:0]   wq2_rptr,
    output reg                   wfull,
    (* keep = 1 *) output reg  [15:0]           wfull_mem,
    (* keep = 1 *) output reg  [15:0]           waddr_1hot,
    output reg  [ADDR_WIDTH:0]   wptr
);

    localparam [ADDR_WIDTH:0] ONE_PTR  = {{ADDR_WIDTH{1'b0}}, 1'b1};
    localparam [ADDR_WIDTH:0] ZERO_PTR = {(ADDR_WIDTH+1){1'b0}};

    (* keep = 1 *) reg                  wfull_ctrl;
    reg  [ADDR_WIDTH:0]  wbin;
    reg  [ADDR_WIDTH:0]  wbin_p1;
    reg  [ADDR_WIDTH:0]  wptr_p1;

    wire                 w_en;
    wire [ADDR_WIDTH:0]  wbin_p2;
    wire [ADDR_WIDTH:0]  wgray_p2;
    wire [ADDR_WIDTH:0]  wbin_next;
    wire [ADDR_WIDTH:0]  wptr_next;
    wire [ADDR_WIDTH:0]  wbin_p1_next;
    wire [ADDR_WIDTH:0]  wptr_p1_next;
    wire [ADDR_WIDTH:0]  wfull_target;
    wire                 wfull_no_inc;
    wire                 wfull_on_inc;
    wire                 wfull_val;

    assign w_en = winc & ~wfull_ctrl;

    // Speculative +2 value computed in parallel from registered wbin_p1
    // Explicit parallel carry-lookahead Gray(wbin_p1 + 1) reduces critical depth
    assign wbin_p2  = wbin_p1 + ONE_PTR;
    assign wgray_p2[0] = ~wbin_p1[1];
    assign wgray_p2[1] = (wbin_p1[1] ^ wbin_p1[2]) ^ (~wbin_p1[1] & wbin_p1[0]);
    assign wgray_p2[2] = (wbin_p1[2] ^ wbin_p1[3]) ^ (~wbin_p1[2] & wbin_p1[1] & wbin_p1[0]);
    assign wgray_p2[3] = (wbin_p1[3] ^ wbin_p1[4]) ^ (~wbin_p1[3] & wbin_p1[2] & wbin_p1[1] & wbin_p1[0]);
    assign wgray_p2[4] =  wbin_p1[4]               ^ ( wbin_p1[3] & wbin_p1[2] & wbin_p1[1] & wbin_p1[0]);

    assign wbin_next    = w_en ? wbin_p1  : wbin;
    assign wptr_next    = w_en ? wptr_p1  : wptr;
    assign wbin_p1_next = w_en ? wbin_p2  : wbin_p1;
    assign wptr_p1_next = w_en ? wgray_p2 : wptr_p1;

    assign wfull_target = {~wq2_rptr[ADDR_WIDTH:ADDR_WIDTH-1], wq2_rptr[ADDR_WIDTH-2:0]};
    assign wfull_no_inc = (wptr    == wfull_target);
    assign wfull_on_inc = (wptr_p1 == wfull_target);
    assign wfull_val    = w_en ? wfull_on_inc : wfull_no_inc;

    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wbin       <= ZERO_PTR;
            wbin_p1    <= ONE_PTR;
            wptr       <= ZERO_PTR;
            wptr_p1    <= ONE_PTR;
            wfull      <= 1'b0;
            wfull_ctrl <= 1'b0;
            wfull_mem  <= 16'h0000;
            waddr_1hot <= 16'h0001;
        end else begin
            wbin       <= wbin_next;
            wbin_p1    <= wbin_p1_next;
            wptr       <= wptr_next;
            wptr_p1    <= wptr_p1_next;
            wfull      <= wfull_val;
            wfull_ctrl <= wfull_val;
            wfull_mem  <= {16{wfull_val}};
            waddr_1hot <= w_en ? {waddr_1hot[14:0], waddr_1hot[15]} : waddr_1hot;
        end
    end

endmodule


// =============================================================================
// Dual-Port Storage Memory Buffer (One-Hot Nibble Write-Enable & Read Isolation)
// =============================================================================
module fifo_mem #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 4
)(
    input  wire                  wclk,
    input  wire                  winc,
    input  wire [15:0]           wfull_mem,
    input  wire [15:0]           waddr_1hot,
    input  wire [DATA_WIDTH-1:0] wdata,
    input  wire [ADDR_WIDTH-1:0] raddr_b0,
    input  wire [ADDR_WIDTH-1:0] raddr_b1,
    input  wire [ADDR_WIDTH-1:0] raddr_b2,
    input  wire [ADDR_WIDTH-1:0] raddr_b3,
    output wire [DATA_WIDTH-1:0] rdata
);

    localparam DEPTH = 1 << ADDR_WIDTH;
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    (* keep = 1 *) wire [DEPTH-1:0] we_lo;
    (* keep = 1 *) wire [DEPTH-1:0] we_hi;

    genvar gi;
    generate
        for (gi = 0; gi < DEPTH; gi = gi + 1) begin : gen_we
            assign we_lo[gi] = winc & ~wfull_mem[gi] & waddr_1hot[gi];
            assign we_hi[gi] = winc & ~wfull_mem[gi] & waddr_1hot[gi];
            always @(posedge wclk) begin
                if (we_lo[gi]) mem[gi][3:0] <= wdata[3:0];
                if (we_hi[gi]) mem[gi][7:4] <= wdata[7:4];
            end
        end
    endgenerate

    // Read 2 bits per replicated address bank (reduces raddr fanout 4x)
    assign rdata[1:0] = mem[raddr_b0][1:0];
    assign rdata[3:2] = mem[raddr_b1][3:2];
    assign rdata[5:4] = mem[raddr_b2][5:4];
    assign rdata[7:6] = mem[raddr_b3][7:6];

endmodule
