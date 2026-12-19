//------------------------------------------------------------------------------
// Tests   (select with +UVM_TESTNAME=<name>; scale with +NUM=<items per sequence>)
//------------------------------------------------------------------------------
class uart_base_test extends uvm_test;
    `uvm_component_utils(uart_base_test)

    uart_env        env;
    uart_cfg        cfg;
    virtual uart_if vif;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        cfg = uart_cfg::type_id::create("cfg");
        void'($value$plusargs("NUM=%d", cfg.num_items));
        uvm_config_db#(uart_cfg)::set(this, "env*", "cfg", cfg);
        env = uart_env::type_id::create("env", this);
        if (!uvm_config_db#(virtual uart_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set for test")
    endfunction

    // Change parity mode - only legal while the DUT is idle
    task set_mode(bit en, bit odd);
        cfg.parity_en  = en;
        cfg.parity_odd = odd;
        vif.cfg_parity_en  <= en;
        vif.cfg_parity_odd <= odd;
        repeat (4) @(posedge vif.clk);
    endtask

    task drain();
        repeat (40 * cfg.bit_clks) @(posedge vif.clk);
    endtask

    // Full-duplex traffic in one parity mode: TX and RX sequences run concurrently
    task run_mode(bit en, bit odd, bit sweep = 1'b1);
        uart_tx_corner_seq tc;
        uart_tx_rand_seq   tr;
        uart_rx_sweep_seq  rs;
        uart_rx_rand_seq   rr;

        set_mode(en, odd);
        `uvm_info("TEST", $sformatf("parity mode %s : %0d random items per sequence",
                  cfg.mode_str(), cfg.num_items), UVM_LOW)
        tc = uart_tx_corner_seq::type_id::create("tc");
        tr = uart_tx_rand_seq::type_id::create("tr");
        rs = uart_rx_sweep_seq::type_id::create("rs");
        rr = uart_rx_rand_seq::type_id::create("rr");
        tr.n = cfg.num_items;
        rr.n = cfg.num_items;
        fork
            begin tc.start(env.tx_agent.seqr); tr.start(env.tx_agent.seqr); end
            begin if (sweep) rs.start(env.rx_agent.seqr); rr.start(env.rx_agent.seqr); end
        join
        drain();
    endtask

    function void report_phase(uvm_phase phase);
        uvm_report_server svr;
        super.report_phase(phase);
        svr = uvm_report_server::get_server();
        if (svr.get_severity_count(UVM_FATAL) + svr.get_severity_count(UVM_ERROR) == 0)
            `uvm_info("RESULT", "TEST PASSED", UVM_NONE)
        else
            `uvm_info("RESULT", "TEST FAILED", UVM_NONE)
    endfunction
endclass

// Quick sanity run: no parity, a handful of items
class uart_smoke_test extends uart_base_test;
    `uvm_component_utils(uart_smoke_test)
    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        phase.raise_objection(this);
        wait (vif.rst_n === 1'b1);
        repeat (4) @(posedge vif.clk);
        cfg.num_items = 5;
        run_mode(1'b0, 1'b0, 1'b0);
        phase.drop_objection(this);
    endtask
endclass

// Full regression test: all three parity modes, directed + constrained-random
class uart_full_test extends uart_base_test;
    `uvm_component_utils(uart_full_test)
    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    task run_phase(uvm_phase phase);
        phase.raise_objection(this);
        wait (vif.rst_n === 1'b1);
        repeat (4) @(posedge vif.clk);
        run_mode(1'b0, 1'b0);       // no parity
        run_mode(1'b1, 1'b0);       // even parity
        run_mode(1'b1, 1'b1);       // odd parity
        phase.drop_objection(this);
    endtask
endclass
