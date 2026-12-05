`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// irq_ctrl
//   Interrupt controller for N sources, fixed priority (source 0 = highest).
//
//   PENDING  sticky; set by an event pulse or a software force; cleared by
//            writing 1 to the bit (W1C). A set (event/force) beats a clear
//            that lands on the same clock.
//   ENABLE   mask; a source only reaches `irq` when its enable bit is 1.
//   ACTIVE   PENDING & ENABLE (read-only, combinational)
//   irq      level output, |ACTIVE
//   irq_id   index of the highest-priority active source
//   irq_valid  1 when any source is active
// -----------------------------------------------------------------------------
module irq_ctrl #(
    parameter N = 4
) (
    input  wire         clk,
    input  wire         rst_n,

    input  wire [N-1:0] events,        // one-clock pulses from sources

    input  wire         wr_status,     // W1C on PENDING
    input  wire         wr_enable,
    input  wire         wr_force,      // W1S on PENDING (software trigger)
    input  wire [31:0]  wdata,

    output reg  [N-1:0] pending,
    output reg  [N-1:0] enable,
    output wire [N-1:0] active,
    output wire         irq,
    output reg  [3:0]   irq_id,
    output wire         irq_valid
);
    wire [N-1:0] clr = wr_status ? wdata[N-1:0] : {N{1'b0}};
    wire [N-1:0] frc = wr_force  ? wdata[N-1:0] : {N{1'b0}};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pending <= {N{1'b0}};
            enable  <= {N{1'b0}};
        end else begin
            pending <= (pending & ~clr) | events | frc;
            if (wr_enable) enable <= wdata[N-1:0];
        end
    end

    assign active    = pending & enable;
    assign irq       = |active;
    assign irq_valid = irq;

    integer i;
    always @(*) begin
        irq_id = 4'd0;
        for (i = N-1; i >= 0; i = i - 1)
            if (active[i]) irq_id = i[3:0];   // lowest index wins (last assignment)
    end
endmodule
