//==============================================================================
// tb_uart_simple.v : plain-Verilog, self-checking UART testbench (Icarus-friendly).
//   STEP 1 of the learning path - the same ideas (drive, monitor, compare) that the
//   UVM environment in tb/uvm builds out of reusable classes.
//
//   T1  TX -> RX loopback, all three parity modes, corner + random bytes
//   T2  RX error detection: bad parity -> rx_perr, bad stop bit -> rx_ferr
//   T3  Glitch rejection: a short low pulse on rxd must NOT create a frame
//   T4  TX frame format: serial decode of txd (start/data/parity/stop, exact timing)
//==============================================================================
`timescale 1ns/1ps
module tb_uart_simple;
    localparam CLK_HZ = 48_000_000, BAUD = 1_000_000;
    localparam BIT_CLKS = 48;                 // 16 * DIV(=3)

    reg clk = 0, rst_n = 0;
    always #5 clk = ~clk;

    reg        pen = 0, podd = 0;
    reg  [7:0] tx_data = 0;  reg tx_valid = 0;  wire tx_ready, txd;
    reg        loop = 1, rxd_drv = 1;
    wire       rxd = loop ? txd : rxd_drv;
    wire [7:0] rx_data; wire rx_valid, rx_perr, rx_ferr;

    uart_top #(.CLK_FREQ_HZ(CLK_HZ), .BAUD_RATE(BAUD)) dut (
        .clk(clk), .rst_n(rst_n), .cfg_parity_en(pen), .cfg_parity_odd(podd),
        .tx_data(tx_data), .tx_valid(tx_valid), .tx_ready(tx_ready), .txd(txd),
        .rxd(rxd), .rx_data(rx_data), .rx_valid(rx_valid), .rx_perr(rx_perr), .rx_ferr(rx_ferr));

    integer errors = 0;
    task check(input cond, input [8*40-1:0] msg);
        if (!cond) begin errors = errors + 1; $display("[ERROR] t=%0t %0s", $time, msg); end
    endtask

    // ---- receive-side recorder -------------------------------------------------
    reg [7:0] got_q [0:1023];  integer got_n = 0;
    reg       got_p, got_f;    integer frames = 0;
    always @(posedge clk) if (rx_valid) begin
        got_q[got_n % 1024] = rx_data; got_n = got_n + 1;
        got_p = rx_perr; got_f = rx_ferr; frames = frames + 1;
    end

    task send(input [7:0] d);
        begin
            @(posedge clk); while (!tx_ready) @(posedge clk);
            #1 tx_data = d; tx_valid = 1;
            @(posedge clk); #1 tx_valid = 0;
        end
    endtask

    task wait_idle; begin repeat (BIT_CLKS * 14) @(posedge clk); end endtask

    // bit-banged serial frame on rxd (loop=0)
    task bang(input [7:0] d, input bad_par, input bad_stop);
        integer i; reg p;
        begin
            p = podd ? ~(^d) : (^d);
            if (bad_par) p = ~p;
            rxd_drv = 0;                      repeat (BIT_CLKS) @(posedge clk);
            for (i = 0; i < 8; i = i + 1) begin rxd_drv = d[i]; repeat (BIT_CLKS) @(posedge clk); end
            if (pen) begin rxd_drv = p;       repeat (BIT_CLKS) @(posedge clk); end
            rxd_drv = bad_stop ? 1'b0 : 1'b1; repeat (BIT_CLKS) @(posedge clk);
            rxd_drv = 1;                      repeat (BIT_CLKS) @(posedge clk);
        end
    endtask

    // ---- independent TX decoder (samples txd mid-bit) ---------------------------
    reg [7:0] dec_q [0:1023]; integer dec_n = 0; reg dec_par_ok = 1, dec_stop_ok = 1;
    integer dec_frames = 0, dec_len_bad = 0;
    integer ti;  reg [7:0] dv; reg pbit; realtime t_start, t_min_next = 0;
    always @(negedge txd) if (rst_n) begin : decode
        t_start = $realtime;
        // a new start bit may not begin before the previous frame (incl. full stop bit) ended
        if (t_start + 1.0 < t_min_next) begin
            errors = errors + 1; $display("[ERROR] t=%0t previous frame too short (stop bit)", $time);
        end
        t_min_next = t_start + (10.0 + (pen ? 1 : 0)) * BIT_CLKS * 10.0;
        repeat (BIT_CLKS/2) @(posedge clk);
        if (txd !== 1'b0) disable decode;
        for (ti = 0; ti < 8; ti = ti + 1) begin
            repeat (BIT_CLKS) @(posedge clk); dv[ti] = txd;
        end
        if (pen) begin repeat (BIT_CLKS) @(posedge clk); pbit = txd;
            if (pbit !== (podd ? ~(^dv) : (^dv))) dec_par_ok = 0; end
        repeat (BIT_CLKS) @(posedge clk);
        if (txd !== 1'b1) dec_stop_ok = 0;
        dec_q[dec_n % 1024] = dv; dec_n = dec_n + 1; dec_frames = dec_frames + 1;
    end

    integer mode, k, base, tx_base, seed = 7;
    reg [7:0] exp_q [0:1023];

    initial begin
        if ($test$plusargs("vcd")) begin $dumpfile("build/simple.vcd"); $dumpvars(0, tb_uart_simple); end
        repeat (8) @(posedge clk); rst_n = 1; repeat (4) @(posedge clk);

        // ---------------- T1 + T4 : loopback in three parity modes ----------------
        for (mode = 0; mode < 3; mode = mode + 1) begin
            pen = (mode != 0); podd = (mode == 2);
            $display("[T1] loopback, parity mode %0d (0=none 1=even 2=odd)", mode);
            base = got_n; tx_base = dec_n;
            send(8'h00); send(8'hFF); send(8'h55); send(8'hAA); send(8'h01); send(8'h80);
            for (k = 0; k < 6;   k = k + 1) exp_q[k] = (k==0)?8'h00:(k==1)?8'hFF:(k==2)?8'h55:(k==3)?8'hAA:(k==4)?8'h01:8'h80;
            for (k = 6; k < 106; k = k + 1) begin exp_q[k] = $random(seed); send(exp_q[k]); end
            wait_idle;
            check(got_n - base == 106, "T1 frame count mismatch");
            for (k = 0; k < 106; k = k + 1) check(got_q[(base+k) % 1024] === exp_q[k], "T1 data mismatch");
            check(got_p === 1'b0 && got_f === 1'b0, "T1 unexpected error flag");
            // T4 : the independent decoder saw the same bytes with correct parity/stop
            check(dec_n - tx_base == 106, "T4 decoded frame count mismatch");
            for (k = 0; k < 106; k = k + 1) check(dec_q[(tx_base+k) % 1024] === exp_q[k], "T4 serial data mismatch");
            check(dec_par_ok && dec_stop_ok, "T4 parity/stop format wrong");
        end

        // ---------------- T2 : RX error flags ----------------
        loop = 0; pen = 1; podd = 0; rxd_drv = 1; repeat (BIT_CLKS) @(posedge clk);
        $display("[T2] RX parity / framing error detection");
        base = frames; bang(8'hA5, 0, 0); check(frames == base+1 && got_p === 0 && got_f === 0 && got_q[(got_n-1)%1024] === 8'hA5, "T2 good frame");
        base = frames; bang(8'h3C, 1, 0); check(frames == base+1 && got_p === 1 && got_f === 0, "T2 bad parity not flagged");
        base = frames; bang(8'h77, 0, 1); check(frames == base+1 && got_p === 0 && got_f === 1, "T2 bad stop not flagged");
        base = frames; bang(8'h42, 0, 0); check(frames == base+1 && got_p === 0 && got_f === 0, "T2 recovery after framing error");
        podd = 1;
        base = frames; bang(8'hC3, 0, 0); check(frames == base+1 && got_p === 0, "T2 odd parity good");
        base = frames; bang(8'hC3, 1, 0); check(frames == base+1 && got_p === 1, "T2 odd parity bad");

        // ---------------- T3 : glitch rejection ----------------
        $display("[T3] glitch rejection");
        base = frames;
        rxd_drv = 0; repeat (BIT_CLKS/4) @(posedge clk); rxd_drv = 1;     // quarter-bit glitch
        wait_idle;
        check(frames == base, "T3 glitch created a frame");
        bang(8'h5A, 0, 0); check(got_q[(got_n-1)%1024] === 8'h5A, "T3 frame after glitch");

        $display("simple TB: %0d frames received, %0d frames decoded", frames, dec_frames);
        if (errors == 0) $display("TEST PASSED"); else $display("TEST FAILED (%0d errors)", errors);
        $finish;
    end

    initial begin #(10 * 4_000_000); $display("TEST FAILED (timeout)"); $finish; end
endmodule
