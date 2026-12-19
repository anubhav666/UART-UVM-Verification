//------------------------------------------------------------------------------
// RX agent : drives serial frames (good / bad parity / bad stop / glitch, with a
//            sender baud-rate error) into rxd and observes the receiver outputs.
//------------------------------------------------------------------------------
typedef uvm_sequencer #(uart_rx_item) uart_rx_sequencer;

class uart_rx_driver extends uvm_driver #(uart_rx_item);
    `uvm_component_utils(uart_rx_driver)
    virtual uart_if vif;
    uart_cfg        cfg;
    uvm_analysis_port #(uart_rx_item) exp_ap;     // what the DUT is expected to receive

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        exp_ap = new("exp_ap", this);
        if (!uvm_config_db#(virtual uart_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set for uart_rx_driver")
        if (!uvm_config_db#(uart_cfg)::get(this, "", "cfg", cfg))
            `uvm_fatal("NOCFG", "uart_cfg not set for uart_rx_driver")
    endfunction

    task wait_clks(int unsigned n);
        repeat (n) @(posedge vif.clk);
    endtask

    task run_phase(uvm_phase phase);
        vif.rxd <= 1'b1;
        wait (vif.rst_n === 1'b1);
        repeat (2) @(posedge vif.clk);
        forever begin
            seq_item_port.get_next_item(req);
            drive_item(req);
            seq_item_port.item_done();
        end
    endtask

    task drive_item(uart_rx_item it);
        bit          bits[$];
        bit          p;
        real         bit_t;
        int unsigned t_prev, t_now;

        wait_clks(it.idle_bits * cfg.bit_clks);
        exp_ap.write(it);

        if (it.kind == RX_GLITCH) begin              // pulse shorter than half a bit
            vif.rxd <= 1'b0;
            wait_clks(cfg.bit_clks / 4);
            vif.rxd <= 1'b1;
            return;
        end

        bits.push_back(1'b0);                          // start
        for (int i = 0; i < 8; i++) bits.push_back(it.data[i]);
        if (it.parity_en) begin
            p = it.parity_odd ? ~(^it.data) : (^it.data);
            if (it.kind == RX_BAD_PARITY) p = ~p;
            bits.push_back(p);
        end
        bits.push_back(it.kind == RX_BAD_STOP ? 1'b0 : 1'b1);   // stop

        // bit boundaries follow the (possibly mismatched) sender baud rate
        bit_t  = real'(cfg.bit_clks) * (1.0 + real'(it.baud_err_pct) / 100.0);
        t_prev = 0;
        for (int i = 0; i < bits.size(); i++) begin
            vif.rxd <= bits[i];
            t_now = int'(real'(i + 1) * bit_t + 0.5);
            wait_clks(t_now - t_prev);
            t_prev = t_now;
        end
        vif.rxd <= 1'b1;
    endtask
endclass

class uart_rx_monitor extends uvm_monitor;
    `uvm_component_utils(uart_rx_monitor)
    virtual uart_if vif;
    uvm_analysis_port #(uart_rx_result) res_ap;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        res_ap = new("res_ap", this);
        if (!uvm_config_db#(virtual uart_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set for uart_rx_monitor")
    endfunction

    task run_phase(uvm_phase phase);
        uart_rx_result r;
        forever begin
            @(posedge vif.clk);
            if (vif.rst_n && vif.rx_valid) begin
                r = uart_rx_result::type_id::create("res");
                r.data = vif.rx_data;
                r.perr = vif.rx_perr;
                r.ferr = vif.rx_ferr;
                res_ap.write(r);
            end
        end
    endtask
endclass

class uart_rx_agent extends uvm_agent;
    `uvm_component_utils(uart_rx_agent)
    uart_rx_sequencer seqr;
    uart_rx_driver    drv;
    uart_rx_monitor   mon;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        mon = uart_rx_monitor::type_id::create("mon", this);
        if (get_is_active() == UVM_ACTIVE) begin
            seqr = uart_rx_sequencer::type_id::create("seqr", this);
            drv  = uart_rx_driver::type_id::create("drv", this);
        end
    endfunction

    function void connect_phase(uvm_phase phase);
        if (get_is_active() == UVM_ACTIVE)
            drv.seq_item_port.connect(seqr.seq_item_export);
    endfunction
endclass
