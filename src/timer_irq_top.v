`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// timer_irq_top
//   APB3 slave wrapping NUM_TIMERS timer channels and an interrupt controller.
//   Zero wait states (pready = 1). pslverr is asserted in the access phase for
//   unmapped addresses; writes to read-only registers are silently ignored.
//
//   Register map (byte addresses, 8-bit paddr, NUM_TIMERS <= 14)
//     0x00  IRQ_STATUS   RW1C  pending bits
//     0x04  IRQ_ENABLE   RW    enable mask
//     0x08  IRQ_ACTIVE   RO    pending & enable
//     0x0C  IRQ_FORCE    WO    write 1 to set pending bit (reads 0)
//     0x10  IRQ_ID       RO    [4] valid, [3:0] highest-priority active source
//     0x20 + 0x10*n      timer n:
//        +0x0 CTRL  +0x4 LOAD  +0x8 COUNT (RO)  +0xC PRESCALE
// -----------------------------------------------------------------------------
module timer_irq_top #(
    parameter NUM_TIMERS = 4
) (
    input  wire        pclk,
    input  wire        presetn,
    input  wire        psel,
    input  wire        penable,
    input  wire        pwrite,
    input  wire [7:0]  paddr,
    input  wire [31:0] pwdata,
    output reg  [31:0] prdata,
    output wire        pready,
    output wire        pslverr,

    output wire        irq,
    output wire [3:0]  irq_id
);
    localparam [3:0] TIMER_BASE_NIB = 4'd2;   // timers start at 0x20

    wire access = psel & penable;
    wire wr     = access & pwrite;
    assign pready = 1'b1;

    // ---- address decode ----
    wire [3:0] nib      = paddr[7:4];
    wire [1:0] woff     = paddr[3:2];
    wire       is_timer = (nib >= TIMER_BASE_NIB) && (nib < TIMER_BASE_NIB + NUM_TIMERS);
    wire [3:0] tidx     = nib - TIMER_BASE_NIB;
    wire       is_glob  = (nib == 4'd0) || ((nib == 4'd1) && (woff == 2'd0));
    wire       addr_ok  = is_glob | is_timer;
    assign pslverr = access & ~addr_ok;

    // ---- timers ----
    wire [NUM_TIMERS-1:0] timer_event;
    wire [31:0]           timer_rdata [0:NUM_TIMERS-1];

    genvar g;
    generate
        for (g = 0; g < NUM_TIMERS; g = g + 1) begin : g_timer
            timer_channel u_timer (
                .clk   (pclk),
                .rst_n (presetn),
                .wr    (wr & is_timer & (tidx == g)),
                .woff  (woff),
                .wdata (pwdata),
                .rdata (timer_rdata[g]),
                .expire(timer_event[g])
            );
        end
    endgenerate

    // ---- interrupt controller ----
    wire [NUM_TIMERS-1:0] pending, enable, active;
    wire                  irq_valid;
    wire [3:0]            id;

    wire glob_wr = wr & is_glob;

    irq_ctrl #(.N(NUM_TIMERS)) u_irq (
        .clk      (pclk),
        .rst_n    (presetn),
        .events   (timer_event),
        .wr_status(glob_wr & (nib == 4'd0) & (woff == 2'd0)),
        .wr_enable(glob_wr & (nib == 4'd0) & (woff == 2'd1)),
        .wr_force (glob_wr & (nib == 4'd0) & (woff == 2'd3)),
        .wdata    (pwdata),
        .pending  (pending),
        .enable   (enable),
        .active   (active),
        .irq      (irq),
        .irq_id   (id),
        .irq_valid(irq_valid)
    );
    assign irq_id = id;

    // ---- read mux (combinational on paddr, sampled by master in access phase) ----
    always @(*) begin
        prdata = 32'd0;
        if (is_timer)
            prdata = timer_rdata[tidx];
        else if (nib == 4'd0) begin
            case (woff)
                2'd0:    prdata = {{(32-NUM_TIMERS){1'b0}}, pending};
                2'd1:    prdata = {{(32-NUM_TIMERS){1'b0}}, enable};
                2'd2:    prdata = {{(32-NUM_TIMERS){1'b0}}, active};
                default: prdata = 32'd0;           // IRQ_FORCE is write-only
            endcase
        end else if (nib == 4'd1 && woff == 2'd0)
            prdata = {27'b0, irq_valid, id};
    end
endmodule
