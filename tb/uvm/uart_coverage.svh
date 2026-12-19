//------------------------------------------------------------------------------
// Functional coverage (covergroups) collected from the agents' analysis ports
//------------------------------------------------------------------------------
`uvm_analysis_imp_decl(_cov_tx)
`uvm_analysis_imp_decl(_cov_rx)
`uvm_analysis_imp_decl(_cov_res)

class uart_coverage extends uvm_component;
    `uvm_component_utils(uart_coverage)

    uvm_analysis_imp_cov_tx  #(uart_tx_item,   uart_coverage) tx_imp;
    uvm_analysis_imp_cov_rx  #(uart_rx_item,   uart_coverage) rx_imp;
    uvm_analysis_imp_cov_res #(uart_rx_result, uart_coverage) res_imp;

    uart_cfg   cfg;
    // sampled values
    bit [7:0]  c_data;
    bit [1:0]  c_mode;            // {parity_en, parity_odd}
    rx_kind_e  c_kind;
    int        c_err;
    bit [1:0]  c_flags;           // {perr, ferr}

    covergroup cg_tx;
        cp_data : coverpoint c_data {
            bins zero  = {8'h00};
            bins ones  = {8'hFF};
            bins a55   = {8'h55};
            bins aaa   = {8'hAA};
            bins low   = {[8'h01:8'h7F]};
            bins high  = {[8'h80:8'hFE]};
        }
        cp_mode : coverpoint c_mode {
            bins none = {2'b00};
            bins even = {2'b10};
            bins odd  = {2'b11};
        }
        x_data_mode : cross cp_data, cp_mode;
    endgroup

    covergroup cg_rx;
        cp_kind : coverpoint c_kind;
        cp_err  : coverpoint c_err {
            bins neg  = {[-2:-1]};
            bins zero = {0};
            bins pos  = {[1:2]};
        }
        cp_mode : coverpoint c_mode {
            bins none = {2'b00};
            bins even = {2'b10};
            bins odd  = {2'b11};
        }
        x_kind_err  : cross cp_kind, cp_err;
        x_kind_mode : cross cp_kind, cp_mode {
            ignore_bins no_parity_no_perr = binsof(cp_kind) intersect {RX_BAD_PARITY} &&
                                            binsof(cp_mode.none);
        }
    endgroup

    covergroup cg_res;
        cp_flags : coverpoint c_flags {
            bins clean       = {2'b00};
            bins parity_err  = {2'b10};
            bins framing_err = {2'b01};
        }
    endgroup

    function new(string name, uvm_component parent);
        super.new(name, parent);
        cg_tx  = new();
        cg_rx  = new();
        cg_res = new();
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        tx_imp  = new("tx_imp",  this);
        rx_imp  = new("rx_imp",  this);
        res_imp = new("res_imp", this);
        if (!uvm_config_db#(uart_cfg)::get(this, "", "cfg", cfg))
            `uvm_fatal("NOCFG", "uart_cfg not set for coverage")
    endfunction

    function void write_cov_tx(uart_tx_item t);
        c_data = t.data;
        c_mode = {cfg.parity_en, cfg.parity_odd};
        cg_tx.sample();
    endfunction

    function void write_cov_rx(uart_rx_item t);
        c_kind = t.kind;
        c_err  = t.baud_err_pct;
        c_mode = {cfg.parity_en, cfg.parity_odd};
        cg_rx.sample();
    endfunction

    function void write_cov_res(uart_rx_result r);
        c_flags = {r.perr, r.ferr};
        cg_res.sample();
    endfunction

    function real total();
        return (cg_tx.get_inst_coverage() + cg_rx.get_inst_coverage() +
                cg_res.get_inst_coverage()) / 3.0;
    endfunction

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("COV", $sformatf("TX %0.1f%%  RX %0.1f%%  RESULT %0.1f%%",
                  cg_tx.get_inst_coverage(), cg_rx.get_inst_coverage(),
                  cg_res.get_inst_coverage()), UVM_NONE)
        `uvm_info("COV", $sformatf("COVERAGE: %0.1f%%", total()), UVM_NONE)
    endfunction
endclass
