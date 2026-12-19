//------------------------------------------------------------------------------
// Environment : TX agent + RX agent + scoreboard + coverage
//------------------------------------------------------------------------------
class uart_env extends uvm_env;
    `uvm_component_utils(uart_env)

    uart_tx_agent   tx_agent;
    uart_rx_agent   rx_agent;
    uart_scoreboard scb;
    uart_coverage   cov;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        tx_agent = uart_tx_agent::type_id::create("tx_agent", this);
        rx_agent = uart_rx_agent::type_id::create("rx_agent", this);
        scb      = uart_scoreboard::type_id::create("scb", this);
        cov      = uart_coverage::type_id::create("cov", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        // TX path
        tx_agent.mon.in_ap.connect(scb.txin_imp);
        tx_agent.mon.in_ap.connect(cov.tx_imp);
        tx_agent.mon.ser_ap.connect(scb.txser_imp);
        // RX path
        rx_agent.drv.exp_ap.connect(scb.rxexp_imp);
        rx_agent.drv.exp_ap.connect(cov.rx_imp);
        rx_agent.mon.res_ap.connect(scb.rxres_imp);
        rx_agent.mon.res_ap.connect(cov.res_imp);
    endfunction
endclass
