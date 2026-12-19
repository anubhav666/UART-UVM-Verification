//------------------------------------------------------------------------------
// Sequences
//------------------------------------------------------------------------------

// ---- TX : directed corner bytes ------------------------------------------------
class uart_tx_corner_seq extends uvm_sequence #(uart_tx_item);
    `uvm_object_utils(uart_tx_corner_seq)
    function new(string name = "uart_tx_corner_seq");
        super.new(name);
    endfunction

    task body();
        bit [7:0] corner [6] = '{8'h00, 8'hFF, 8'h55, 8'hAA, 8'h01, 8'h80};
        foreach (corner[i]) begin
            req = uart_tx_item::type_id::create("req");
            start_item(req);
            req.data = corner[i];
            req.gap  = 0;
            finish_item(req);
        end
    endtask
endclass

// ---- TX : constrained-random bytes ---------------------------------------------
class uart_tx_rand_seq extends uvm_sequence #(uart_tx_item);
    `uvm_object_utils(uart_tx_rand_seq)
    int unsigned n = 20;
    function new(string name = "uart_tx_rand_seq");
        super.new(name);
    endfunction

    task body();
        repeat (n) begin
            req = uart_tx_item::type_id::create("req");
            start_item(req);
            if (!req.randomize()) `uvm_fatal("RAND", "uart_tx_item randomize failed")
            finish_item(req);
        end
    endtask
endclass

// ---- RX : directed sweep, every frame kind x {-2, 0, +2} % baud error -----------
class uart_rx_sweep_seq extends uvm_sequence #(uart_rx_item);
    `uvm_object_utils(uart_rx_sweep_seq)
    uart_cfg cfg;
    function new(string name = "uart_rx_sweep_seq");
        super.new(name);
    endfunction

    task body();
        int errs [3] = '{-2, 0, 2};
        if (!uvm_config_db#(uart_cfg)::get(m_sequencer, "", "cfg", cfg))
            `uvm_fatal("NOCFG", "uart_cfg not found by uart_rx_sweep_seq")
        for (int k = 0; k < 4; k++) begin
            foreach (errs[j]) begin
                if (k == RX_BAD_PARITY && !cfg.parity_en) continue;   // meaningless without parity
                req = uart_rx_item::type_id::create("req");
                start_item(req);
                req.kind         = rx_kind_e'(k);
                req.baud_err_pct = errs[j];
                req.data         = $urandom;
                req.idle_bits    = 2;
                req.parity_en    = cfg.parity_en;
                req.parity_odd   = cfg.parity_odd;
                finish_item(req);
            end
        end
    endtask
endclass

// ---- RX : constrained-random frames ---------------------------------------------
class uart_rx_rand_seq extends uvm_sequence #(uart_rx_item);
    `uvm_object_utils(uart_rx_rand_seq)
    uart_cfg     cfg;
    int unsigned n = 20;
    function new(string name = "uart_rx_rand_seq");
        super.new(name);
    endfunction

    task body();
        if (!uvm_config_db#(uart_cfg)::get(m_sequencer, "", "cfg", cfg))
            `uvm_fatal("NOCFG", "uart_cfg not found by uart_rx_rand_seq")
        repeat (n) begin
            req = uart_rx_item::type_id::create("req");
            start_item(req);
            req.parity_en  = cfg.parity_en;      // state variables used by the constraints
            req.parity_odd = cfg.parity_odd;
            if (!req.randomize()) `uvm_fatal("RAND", "uart_rx_item randomize failed")
            finish_item(req);
        end
    endtask
endclass
