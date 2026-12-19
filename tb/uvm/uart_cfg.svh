//------------------------------------------------------------------------------
// uart_cfg : configuration object shared by test, agents, scoreboard, sequences
//------------------------------------------------------------------------------
class uart_cfg extends uvm_object;
    `uvm_object_utils(uart_cfg)

    bit          parity_en  = 1'b0;
    bit          parity_odd = 1'b0;
    int unsigned bit_clks   = 48;     // clk cycles per UART bit (= 16 * DIV in the DUT)
    int unsigned num_items  = 30;     // random items per sequence and parity mode

    function new(string name = "uart_cfg");
        super.new(name);
    endfunction

    function string mode_str();
        return !parity_en ? "NONE" : (parity_odd ? "ODD" : "EVEN");
    endfunction
endclass
