//------------------------------------------------------------------------------
// TX agent : drives bytes into the DUT transmitter, observes (a) every byte the
//            DUT accepts and (b) every serial frame appearing on txd.
//------------------------------------------------------------------------------
typedef uvm_sequencer #(uart_tx_item) uart_tx_sequencer;

class uart_tx_driver extends uvm_driver #(uart_tx_item);
    `uvm_component_utils(uart_tx_driver)
    virtual uart_if vif;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db#(virtual uart_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set for uart_tx_driver")
    endfunction

    task run_phase(uvm_phase phase);
        vif.tx_valid <= 1'b0;
        wait (vif.rst_n === 1'b1);
        repeat (2) @(posedge vif.clk);
        forever begin
            seq_item_port.get_next_item(req);
            repeat (req.gap) @(posedge vif.clk);
            vif.tx_data  <= req.data;
            vif.tx_valid <= 1'b1;
            do @(posedge vif.clk); while (vif.tx_ready !== 1'b1);   // handshake edge
            vif.tx_valid <= 1'b0;
            seq_item_port.item_done();
        end
    endtask
endclass

class uart_tx_monitor extends uvm_monitor;
    `uvm_component_utils(uart_tx_monitor)
    virtual uart_if vif;
    uart_cfg        cfg;
    uvm_analysis_port #(uart_tx_item)    in_ap;     // bytes accepted by the DUT
    uvm_analysis_port #(uart_frame_item) ser_ap;    // frames decoded from txd

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        in_ap  = new("in_ap",  this);
        ser_ap = new("ser_ap", this);
        if (!uvm_config_db#(virtual uart_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "virtual interface not set for uart_tx_monitor")
        if (!uvm_config_db#(uart_cfg)::get(this, "", "cfg", cfg))
            `uvm_fatal("NOCFG", "uart_cfg not set for uart_tx_monitor")
    endfunction

    task run_phase(uvm_phase phase);
        fork
            collect_in();
            collect_serial();
        join
    endtask

    // every byte accepted by the transmitter (valid && ready)
    task collect_in();
        uart_tx_item t;
        forever begin
            @(posedge vif.clk);
            if (vif.rst_n && vif.tx_valid && vif.tx_ready) begin
                t = uart_tx_item::type_id::create("t_in");
                t.data = vif.tx_data;
                in_ap.write(t);
            end
        end
    endtask

    // Decode txd: find the start edge, then sample every bit in its middle.
    // Also checks that every edge on txd lies exactly on a bit boundary.
    task collect_serial();
        bit          prev = 1'b1;
        bit          v, last_v;
        int unsigned nbits, e, k;
        uart_frame_item f;
        forever begin
            @(posedge vif.clk);
            if (vif.rst_n && prev === 1'b1 && vif.txd === 1'b0) begin
                f      = uart_frame_item::type_id::create("frame");
                nbits  = 1 + 8 + (cfg.parity_en ? 1 : 0) + 1;
                last_v = 1'b0;
                for (e = 0; e < nbits * cfg.bit_clks; e++) begin
                    if (e != 0) @(posedge vif.clk);
                    v = vif.txd;
                    if (e != 0 && v !== last_v && (e % cfg.bit_clks) != 0)
                        `uvm_error("TX_TIMING",
                            $sformatf("txd edge off the bit grid (clk %0d of frame, bit = %0d clks)",
                                      e, cfg.bit_clks))
                    last_v = v;
                    if ((e % cfg.bit_clks) == cfg.bit_clks / 2) begin
                        k = e / cfg.bit_clks;                // bit index inside frame
                        if (k == 0)                              f.start_bit = v;
                        else if (k <= 8)                         f.data[k-1] = v;
                        else if (cfg.parity_en && k == 9)        f.par_bit   = v;
                        else                                     f.stop_bit  = v;
                    end
                end
                prev = v;
                ser_ap.write(f);
            end else prev = vif.txd;
        end
    endtask
endclass

class uart_tx_agent extends uvm_agent;
    `uvm_component_utils(uart_tx_agent)
    uart_tx_sequencer seqr;
    uart_tx_driver    drv;
    uart_tx_monitor   mon;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        mon = uart_tx_monitor::type_id::create("mon", this);
        if (get_is_active() == UVM_ACTIVE) begin
            seqr = uart_tx_sequencer::type_id::create("seqr", this);
            drv  = uart_tx_driver::type_id::create("drv", this);
        end
    endfunction

    function void connect_phase(uvm_phase phase);
        if (get_is_active() == UVM_ACTIVE)
            drv.seq_item_port.connect(seqr.seq_item_export);
    endfunction
endclass
