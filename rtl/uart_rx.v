//==============================================================================
// uart_rx.v : UART receiver with 16x oversampling.
//
//   * 2-flop synchroniser on rxd (asynchronous input)
//   * Start-bit validation: line is re-checked at the middle of the start bit,
//     so glitches shorter than ~half a bit are ignored
//   * Every bit sampled at its middle (16 ticks apart)  -> tolerates baud-rate
//     mismatch of a few percent
//   * Outputs a one-cycle rx_valid pulse with rx_data, rx_perr (parity error) and
//     rx_ferr (framing error: stop bit sampled 0). After a framing error the
//     receiver waits for the line to return high (break condition safe).
//   * No FIFO: the consumer must capture rx_data in the rx_valid cycle.
//
//   Bug injection (for testbench-quality / mutation runs, see README):
//   +define+BUG_RX_EARLY_SAMPLE  BUG_RX_NO_GLITCH_FILTER  BUG_RX_NO_PERR  BUG_RX_VALID_2CYC
//==============================================================================
`timescale 1ns/1ps
module uart_rx (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tick16,
    input  wire       rxd,
    input  wire       parity_en,
    input  wire       parity_odd,
    output reg  [7:0] data,
    output reg        valid,
    output reg        perr,
    output reg        ferr
);
    localparam [2:0] S_IDLE = 3'd0, S_START = 3'd1, S_DATA = 3'd2,
                     S_PAR  = 3'd3, S_STOP  = 3'd4, S_WAIT = 3'd5;

    reg rxd_m, rxd_s;                       // synchroniser
    always @(posedge clk) begin
        if (!rst_n) begin rxd_m <= 1'b1; rxd_s <= 1'b1; end
        else        begin rxd_m <= rxd;  rxd_s <= rxd_m; end
    end

    reg [2:0] state;
    reg [3:0] cnt;
    reg [2:0] bitn;
    reg [7:0] shreg;
    reg       par_rx;
`ifdef BUG_RX_VALID_2CYC
    reg       vs;
`endif

    wire exp_par = parity_odd ? ~(^shreg) : (^shreg);

    always @(posedge clk) begin
`ifdef BUG_RX_VALID_2CYC
        valid <= 1'b0;                      // BUG: rx_valid stretched to two cycles
        if (valid && !vs) begin valid <= 1'b1; vs <= 1'b1; end else vs <= 1'b0;
`else
        valid <= 1'b0;                      // default: pulse
`endif
        if (!rst_n) begin
            state  <= S_IDLE;
            cnt    <= 4'd0;
            bitn   <= 3'd0;
            shreg  <= 8'd0;
            par_rx <= 1'b0;
            data   <= 8'd0;
            perr   <= 1'b0;
            ferr   <= 1'b0;
        end else begin
            case (state)
                S_IDLE: if (!rxd_s) begin
                    cnt   <= 4'd0;
                    state <= S_START;
                end
                // check the middle of the start bit (8 ticks) to reject glitches
                S_START: if (tick16) begin
`ifdef BUG_RX_EARLY_SAMPLE
                    if (cnt == 4'd1) begin                    // BUG: start checked too early
`else
                    if (cnt == 4'd7) begin
`endif
`ifdef BUG_RX_NO_GLITCH_FILTER
                        if (1'b1) begin                       // BUG: no start-bit validation
`else
                        if (!rxd_s) begin
`endif
                            cnt   <= 4'd0;
                            bitn  <= 3'd0;
                            state <= S_DATA;
                        end else state <= S_IDLE;          // false start
                    end else cnt <= cnt + 4'd1;
                end
                S_DATA: if (tick16) begin
                    if (cnt == 4'd15) begin
                        cnt   <= 4'd0;
                        shreg <= {rxd_s, shreg[7:1]};
                        if (bitn == 3'd7) state <= parity_en ? S_PAR : S_STOP;
                        else              bitn  <= bitn + 3'd1;
                    end else cnt <= cnt + 4'd1;
                end
                S_PAR: if (tick16) begin
                    if (cnt == 4'd15) begin
                        par_rx <= rxd_s;
                        cnt    <= 4'd0;
                        state  <= S_STOP;
                    end else cnt <= cnt + 4'd1;
                end
                S_STOP: if (tick16) begin
                    if (cnt == 4'd15) begin
                        data  <= shreg;
                        valid <= 1'b1;
`ifdef BUG_RX_NO_PERR
                        perr  <= 1'b0;                        // BUG: parity error never flagged
`else
                        perr  <= parity_en & (par_rx != exp_par);
`endif
                        ferr  <= ~rxd_s;
                        state <= rxd_s ? S_IDLE : S_WAIT;
                    end else cnt <= cnt + 4'd1;
                end
                S_WAIT: if (rxd_s) state <= S_IDLE;
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
