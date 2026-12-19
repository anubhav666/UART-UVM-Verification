//------------------------------------------------------------------------------
// Scoreboard : two independent checks
//   TX path : every byte accepted by the DUT must come out on txd as a correct
//             serial frame (start=0, data LSB first, parity, stop=1), in order.
//   RX path : every frame driven on rxd must produce exactly one rx_valid with the
//             right data and the right perr / ferr flags; glitches must produce none.
//------------------------------------------------------------------------------
`uvm_analysis_imp_decl(_txin)
`uvm_analysis_imp_decl(_txser)
`uvm_analysis_imp_decl(_rxexp)
`uvm_analysis_imp_decl(_rxres)

class uart_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(uart_scoreboard)

    uvm_analysis_imp_txin  #(uart_tx_item,    uart_scoreboard) txin_imp;
    uvm_analysis_imp_txser #(uart_frame_item, uart_scoreboard) txser_imp;
    uvm_analysis_imp_rxexp #(uart_rx_item,    uart_scoreboard) rxexp_imp;
    uvm_analysis_imp_rxres #(uart_rx_result,  uart_scoreboard) rxres_imp;

    uart_cfg      cfg;
    uart_tx_item  txq[$];
    uart_rx_item  rxq[$];

    int tx_pass, tx_fail, rx_pass, rx_fail, glitches, rx_perr_seen, rx_ferr_seen;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        txin_imp  = new("txin_imp",  this);
        txser_imp = new("txser_imp", this);
        rxexp_imp = new("rxexp_imp", this);
        rxres_imp = new("rxres_imp", this);
        if (!uvm_config_db#(uart_cfg)::get(this, "", "cfg", cfg))
            `uvm_fatal("NOCFG", "uart_cfg not set for scoreboard")
    endfunction

    // ---- TX path --------------------------------------------------------------
    function void write_txin(uart_tx_item t);
        txq.push_back(t);
    endfunction

    function void write_txser(uart_frame_item f);
        uart_tx_item exp;
        bit          exp_par, ok;
        if (txq.size() == 0) begin
            `uvm_error("SCB_TX", {"serial frame with no pending byte: ", f.convert2string()})
            tx_fail++;
            return;
        end
        exp = txq.pop_front();
        ok  = 1'b1;
        if (f.start_bit !== 1'b0) begin
            `uvm_error("SCB_TX", "start bit is not 0") ok = 1'b0;
        end
        if (f.data !== exp.data) begin
            `uvm_error("SCB_TX", $sformatf("data mismatch: sent 0x%02h, txd carried 0x%02h", exp.data, f.data))
            ok = 1'b0;
        end
        if (cfg.parity_en) begin
            exp_par = cfg.parity_odd ? ~(^exp.data) : (^exp.data);
            if (f.par_bit !== exp_par) begin
                `uvm_error("SCB_TX", $sformatf("parity bit wrong for 0x%02h (%s): exp %0b got %0b",
                           exp.data, cfg.mode_str(), exp_par, f.par_bit))
                ok = 1'b0;
            end
        end
        if (f.stop_bit !== 1'b1) begin
            `uvm_error("SCB_TX", "stop bit is not 1") ok = 1'b0;
        end
        if (ok) tx_pass++; else tx_fail++;
    endfunction

    // ---- RX path --------------------------------------------------------------
    function void write_rxexp(uart_rx_item t);
        if (t.kind == RX_GLITCH) glitches++;           // expect NO result for a glitch
        else                     rxq.push_back(t);
    endfunction

    function void write_rxres(uart_rx_result r);
        uart_rx_item exp;
        bit          exp_p, exp_f, ok;
        if (rxq.size() == 0) begin
            `uvm_error("SCB_RX", {"unexpected rx_valid (glitch accepted or duplicate frame): ", r.convert2string()})
            rx_fail++;
            return;
        end
        exp   = rxq.pop_front();
        exp_p = (exp.kind == RX_BAD_PARITY);
        exp_f = (exp.kind == RX_BAD_STOP);
        ok    = 1'b1;
        if (r.data !== exp.data) begin
            `uvm_error("SCB_RX", $sformatf("data mismatch: driven 0x%02h, received 0x%02h  [%s]",
                       exp.data, r.data, exp.convert2string()))
            ok = 1'b0;
        end
        if (r.perr !== exp_p) begin
            `uvm_error("SCB_RX", $sformatf("perr exp %0b got %0b  [%s]", exp_p, r.perr, exp.convert2string()))
            ok = 1'b0;
        end
        if (r.ferr !== exp_f) begin
            `uvm_error("SCB_RX", $sformatf("ferr exp %0b got %0b  [%s]", exp_f, r.ferr, exp.convert2string()))
            ok = 1'b0;
        end
        if (r.perr) rx_perr_seen++;
        if (r.ferr) rx_ferr_seen++;
        if (ok) rx_pass++; else rx_fail++;
    endfunction

    // ---- end of test ----------------------------------------------------------
    function void check_phase(uvm_phase phase);
        super.check_phase(phase);
        if (txq.size() != 0)
            `uvm_error("SCB_TX", $sformatf("%0d byte(s) accepted but never seen on txd", txq.size()))
        if (rxq.size() != 0)
            `uvm_error("SCB_RX", $sformatf("%0d frame(s) driven but never received", rxq.size()))
        if (tx_pass + tx_fail == 0)
            `uvm_error("SCB_TX", "no TX traffic was checked (vacuous test)")
        if (rx_pass + rx_fail == 0)
            `uvm_error("SCB_RX", "no RX traffic was checked (vacuous test)")
    endfunction

    function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("SCB", $sformatf("TX frames: %0d pass / %0d fail", tx_pass, tx_fail), UVM_NONE)
        `uvm_info("SCB", $sformatf("RX frames: %0d pass / %0d fail  (parity errs detected %0d, framing errs detected %0d, glitches rejected %0d)",
                  rx_pass, rx_fail, rx_perr_seen, rx_ferr_seen, glitches), UVM_NONE)
    endfunction
endclass
