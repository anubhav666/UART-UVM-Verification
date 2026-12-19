//==============================================================================
// uart_tx.v : UART transmitter, 8 data bits, LSB first, 1 stop bit,
//             optional parity (even/odd). Idle line = 1.
//
//   Handshake : data is accepted in the cycle where valid && ready.
//               ready is high only in IDLE, so hold valid until ready.
//   Frame     : START(0) D0..D7 [PARITY] STOP(1), every bit lasts exactly 16 ticks.
//   Parity    : even -> parity bit = ^data ; odd -> parity bit = ~^data
//   Config    : parity_en / parity_odd are latched when the byte is accepted.
//
//   Bug injection (for testbench-quality / mutation runs, see README):
//   +define+BUG_TX_PARITY  +define+BUG_TX_STOP_SHORT
//==============================================================================
`timescale 1ns/1ps
module uart_tx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tick16,
    input  wire [7:0] data,
    input  wire       valid,
    output wire       ready,
    input  wire       parity_en,
    input  wire       parity_odd,
    output reg        txd
);
    localparam [2:0] S_IDLE = 3'd0, S_SYNC = 3'd1, S_START = 3'd2,
                     S_DATA = 3'd3, S_PAR  = 3'd4, S_STOP  = 3'd5;

    reg [2:0] state;
    reg [3:0] cnt;          // ticks inside the current bit (0..15)
    reg [2:0] bitn;         // data bit index
    reg [7:0] shreg;
    reg       par_bit;
    reg       pen_q;

    assign ready = (state == S_IDLE);

    always @(posedge clk) begin
        if (!rst_n) begin
            state   <= S_IDLE;
            txd     <= 1'b1;
            cnt     <= 4'd0;
            bitn    <= 3'd0;
            shreg   <= 8'd0;
            par_bit <= 1'b0;
            pen_q   <= 1'b0;
        end else begin
            case (state)
                S_IDLE: begin
                    txd <= 1'b1;
                    if (valid) begin
                        shreg   <= data;
`ifdef BUG_TX_PARITY
                        par_bit <= parity_odd ? (^data) : ~(^data);   // BUG: parity polarity inverted
`else
                        par_bit <= parity_odd ? ~(^data) : (^data);
`endif
                        pen_q   <= parity_en;
                        state   <= S_SYNC;
                    end
                end
                // wait for a tick so every bit is exactly 16 ticks long
                S_SYNC: if (tick16) begin
                    txd   <= 1'b0;
                    cnt   <= 4'd0;
                    state <= S_START;
                end
                S_START: if (tick16) begin
                    if (cnt == 4'd15) begin
                        txd   <= shreg[0];
                        shreg <= {1'b0, shreg[7:1]};
                        bitn  <= 3'd0;
                        cnt   <= 4'd0;
                        state <= S_DATA;
                    end else cnt <= cnt + 4'd1;
                end
                S_DATA: if (tick16) begin
                    if (cnt == 4'd15) begin
                        cnt <= 4'd0;
                        if (bitn == 3'd7) begin
                            if (pen_q) begin txd <= par_bit; state <= S_PAR;  end
                            else       begin txd <= 1'b1;    state <= S_STOP; end
                        end else begin
                            txd   <= shreg[0];
                            shreg <= {1'b0, shreg[7:1]};
                            bitn  <= bitn + 3'd1;
                        end
                    end else cnt <= cnt + 4'd1;
                end
                S_PAR: if (tick16) begin
                    if (cnt == 4'd15) begin
                        txd   <= 1'b1;
                        cnt   <= 4'd0;
                        state <= S_STOP;
                    end else cnt <= cnt + 4'd1;
                end
                S_STOP: if (tick16) begin
`ifdef BUG_TX_STOP_SHORT
                    if (cnt == 4'd7)  state <= S_IDLE;            // BUG: stop bit only half long
`else
                    if (cnt == 4'd15) state <= S_IDLE;
`endif
                    else              cnt   <= cnt + 4'd1;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
