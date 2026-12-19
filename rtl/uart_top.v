//==============================================================================
// uart_top.v : full-duplex UART (independent TX and RX paths sharing a baud
//              generator).  Frame format: 8 data bits, LSB first, 1 stop bit,
//              optional even/odd parity (static configuration).
//
//   BAUD_RATE and CLK_FREQ_HZ set the divider: DIV = round(CLK / (16 * BAUD)).
//   Defaults: 50 MHz / 115200  ->  DIV = 27  (0.5 % baud error).
//   The testbenches use 48 MHz / 1 Mbaud -> DIV = 3 (48 clk per bit) for speed.
//==============================================================================
`timescale 1ns/1ps
module uart_top #(
    parameter CLK_FREQ_HZ = 50_000_000,
    parameter BAUD_RATE   = 115_200
) (
    input  wire       clk,
    input  wire       rst_n,
    // static configuration (do not change while a frame is in flight)
    input  wire       cfg_parity_en,
    input  wire       cfg_parity_odd,
    // transmit side
    input  wire [7:0] tx_data,
    input  wire       tx_valid,
    output wire       tx_ready,
    output wire       txd,
    // receive side
    input  wire       rxd,
    output wire [7:0] rx_data,
    output wire       rx_valid,
    output wire       rx_perr,
    output wire       rx_ferr
);
    localparam DIV_CALC = (CLK_FREQ_HZ + 8*BAUD_RATE) / (16*BAUD_RATE);
    localparam DIV      = (DIV_CALC < 1) ? 1 : DIV_CALC;

    wire tick16;

    uart_baud_gen #(.DIV(DIV)) u_baud (.clk(clk), .rst_n(rst_n), .tick16(tick16));

    uart_tx u_tx (
        .clk(clk), .rst_n(rst_n), .tick16(tick16),
        .data(tx_data), .valid(tx_valid), .ready(tx_ready),
        .parity_en(cfg_parity_en), .parity_odd(cfg_parity_odd),
        .txd(txd)
    );

    uart_rx u_rx (
        .clk(clk), .rst_n(rst_n), .tick16(tick16),
        .rxd(rxd),
        .parity_en(cfg_parity_en), .parity_odd(cfg_parity_odd),
        .data(rx_data), .valid(rx_valid), .perr(rx_perr), .ferr(rx_ferr)
    );
endmodule
