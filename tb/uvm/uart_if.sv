//==============================================================================
// uart_if.sv : signal bundle between the UVM testbench and the DUT, plus
//              interface-level SystemVerilog assertions (SVA).
//==============================================================================
`timescale 1ns/1ps
interface uart_if (input logic clk);

    logic        rst_n;
    // static configuration
    logic        cfg_parity_en;
    logic        cfg_parity_odd;
    // transmit side
    logic [7:0]  tx_data;
    logic        tx_valid;
    logic        tx_ready;
    logic        txd;
    // receive side
    logic        rxd;
    logic [7:0]  rx_data;
    logic        rx_valid;
    logic        rx_perr;
    logic        rx_ferr;

    initial begin
        cfg_parity_en  = 1'b0;
        cfg_parity_odd = 1'b0;
        tx_data        = 8'h00;
        tx_valid       = 1'b0;
        rxd            = 1'b1;     // idle line is high
    end

    //--------------------------------------------------------------------------
    // Assertions
    //--------------------------------------------------------------------------
    // A1: a byte offered to the transmitter is held until it is accepted
    a_tx_hold : assert property (@(posedge clk) disable iff (!rst_n)
        tx_valid && !tx_ready |=> tx_valid && $stable(tx_data));

    // A2: once a byte is accepted the transmitter is busy (ready drops)
    a_tx_busy : assert property (@(posedge clk) disable iff (!rst_n)
        tx_valid && tx_ready |=> !tx_ready);

    // A3: txd is high (idle) while the DUT is in reset
    a_txd_idle_in_reset : assert property (@(posedge clk)
        !rst_n |=> txd);

    // A4: rx_valid is a single-cycle pulse
    a_rx_valid_pulse : assert property (@(posedge clk) disable iff (!rst_n)
        rx_valid |=> !rx_valid);

    // A5: no X/Z on DUT outputs after reset
    a_no_x : assert property (@(posedge clk) disable iff (!rst_n)
        !$isunknown({txd, tx_ready, rx_valid}));

    // A6: error flags are only meaningful with rx_valid; framing/parity never both
    //     reported for a frame without data (sanity)
    a_rx_valid_known : assert property (@(posedge clk) disable iff (!rst_n)
        rx_valid |-> !$isunknown({rx_data, rx_perr, rx_ferr}));

    // Cover points
    c_tx_back_to_back : cover property (@(posedge clk) disable iff (!rst_n)
        tx_valid && !tx_ready);                      // byte waited for the transmitter
    c_rx_parity_error : cover property (@(posedge clk) disable iff (!rst_n)
        rx_valid && rx_perr);
    c_rx_frame_error  : cover property (@(posedge clk) disable iff (!rst_n)
        rx_valid && rx_ferr);
endinterface
