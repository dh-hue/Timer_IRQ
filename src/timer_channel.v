`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// timer_channel
//   One programmable down-counter with a 16-bit prescaler.
//
//   Registers (word offset, woff[1:0]):
//     0  CTRL      [0] EN        1 = run. Self-clears when a one-shot expires.
//                  [1] PERIODIC  1 = auto-reload on expiry, 0 = one-shot
//     1  LOAD      [31:0] reload value (number of ticks per period)
//     2  COUNT     [31:0] current count (read-only)
//     3  PRESCALE  [15:0] tick every (PRESCALE + 1) clocks
//
//   Behaviour:
//     * Writing EN 0->1 loads COUNT from LOAD and restarts the prescaler.
//       Writing EN=1 while already running does NOT reload.
//     * COUNT decrements on each tick. When COUNT <= 1 at a tick the channel
//       expires: `expire` pulses for one clock, then COUNT reloads (periodic)
//       or EN clears (one-shot).
//     * Period = LOAD * (PRESCALE + 1) clocks. LOAD = 0 behaves like LOAD = 1.
//     * `expire` is a registered one-clock pulse, high LOAD*(PRESCALE+1) clocks
//       after the clock edge on which EN was written.
// -----------------------------------------------------------------------------
module timer_channel (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        wr,        // write strobe (one clock)
    input  wire [1:0]  woff,      // register word offset (read and write)
    input  wire [31:0] wdata,
    output reg  [31:0] rdata,
    output reg         expire
);
    reg         en;
    reg         periodic;
    reg  [31:0] load;
    reg  [31:0] count;
    reg  [15:0] presc;
    reg  [15:0] pcnt;

    always @(*) begin
        case (woff)
            2'd0:    rdata = {30'b0, periodic, en};
            2'd1:    rdata = load;
            2'd2:    rdata = count;
            default: rdata = {16'b0, presc};
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            en       <= 1'b0;
            periodic <= 1'b0;
            load     <= 32'd0;
            count    <= 32'd0;
            presc    <= 16'd0;
            pcnt     <= 16'd0;
            expire   <= 1'b0;
        end else begin
            expire <= 1'b0;

            // ---- counting ----
            if (en) begin
                if (pcnt >= presc) begin
                    pcnt <= 16'd0;
                    if (count <= 32'd1) begin
                        expire <= 1'b1;
                        if (periodic) begin
                            count <= load;
                        end else begin
                            count <= 32'd0;
                            en    <= 1'b0;
                        end
                    end else begin
                        count <= count - 32'd1;
                    end
                end else begin
                    pcnt <= pcnt + 16'd1;
                end
            end

            // ---- register writes (override counting on the same clock) ----
            if (wr) begin
                case (woff)
                    2'd0: begin
                        en       <= wdata[0];
                        periodic <= wdata[1];
                        if (wdata[0] && !en) begin
                            count <= load;
                            pcnt  <= 16'd0;
                        end
                    end
                    2'd1:    load  <= wdata;
                    2'd3:    presc <= wdata[15:0];
                    default: ;   // COUNT is read-only
                endcase
            end
        end
    end
endmodule
