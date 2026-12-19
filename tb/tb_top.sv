//==============================================================================
// tb_top.sv : clock, reset, DUT, interface and UVM start-up
//   48 MHz / 1 Mbaud -> DIV = 3 -> 48 clk per UART bit (fast to simulate)
//==============================================================================
`timescale 1ns/1ps
module tb_top;
    import uvm_pkg::*;
    import uart_pkg::*;
    `include "uvm_macros.svh"

    logic clk = 1'b0;
    always #5 clk = ~clk;

    uart_if vif (clk);

    uart_top #(.CLK_FREQ_HZ(48_000_000), .BAUD_RATE(1_000_000)) dut (
        .clk            (clk),
        .rst_n          (vif.rst_n),
        .cfg_parity_en  (vif.cfg_parity_en),
        .cfg_parity_odd (vif.cfg_parity_odd),
        .tx_data        (vif.tx_data),
        .tx_valid       (vif.tx_valid),
        .tx_ready       (vif.tx_ready),
        .txd            (vif.txd),
        .rxd            (vif.rxd),
        .rx_data        (vif.rx_data),
        .rx_valid       (vif.rx_valid),
        .rx_perr        (vif.rx_perr),
        .rx_ferr        (vif.rx_ferr)
    );

    initial begin
        vif.rst_n = 1'b0;
        repeat (10) @(posedge clk);
        vif.rst_n <= 1'b1;
    end

    initial begin
        // waveform dump: build with TRACE=1 (Verilator) and run with +WAVE
        if ($test$plusargs("WAVE")) begin
            $dumpfile("build/uart_uvm.vcd");
            $dumpvars(0, tb_top);
        end
        uvm_config_db#(virtual uart_if)::set(null, "*", "vif", vif);
        run_test();
    end

    // watchdog (simulation time)
    initial begin
        #200_000_000;
        $display("TEST FAILED (watchdog timeout)");
        $finish;
    end
endmodule
