//------------------------------------------------------------------------------
// Transaction classes
//------------------------------------------------------------------------------
typedef enum {RX_GOOD, RX_BAD_PARITY, RX_BAD_STOP, RX_GLITCH} rx_kind_e;

// ---- byte sent into the transmitter (parallel -> serial) ---------------------
class uart_tx_item extends uvm_sequence_item;
    rand bit [7:0]   data;
    rand int unsigned gap;                      // idle clocks before the byte is offered

    constraint c_gap  { gap  dist { 0 := 50, [1:30] :/ 40, [31:300] :/ 10 }; }
    constraint c_data { data dist { 8'h00 := 4, 8'hFF := 4, 8'h55 := 4, 8'hAA := 4,
                                    [8'h01:8'hFE] :/ 84 }; }

    `uvm_object_utils(uart_tx_item)
    function new(string name = "uart_tx_item");
        super.new(name);
    endfunction
    function string convert2string();
        return $sformatf("TX data=0x%02h gap=%0d", data, gap);
    endfunction
endclass

// ---- serial frame driven into the receiver (serial -> parallel) --------------
class uart_rx_item extends uvm_sequence_item;
    rand bit [7:0]    data;
    rand rx_kind_e    kind;
    rand int          baud_err_pct;            // sender baud error: -2 .. +2 %
    rand int unsigned idle_bits;               // idle bit-times before the frame
    bit               parity_en;               // copied from cfg (not randomised)
    bit               parity_odd;

    constraint c_kind { kind dist { RX_GOOD := 70, RX_BAD_PARITY := 10,
                                    RX_BAD_STOP := 10, RX_GLITCH := 10 };
                        (!parity_en) -> (kind != RX_BAD_PARITY); }
    constraint c_err  { baud_err_pct inside {[-2:2]}; }
    constraint c_idle { idle_bits    inside {[1:4]}; }

    `uvm_object_utils(uart_rx_item)
    function new(string name = "uart_rx_item");
        super.new(name);
    endfunction
    function string convert2string();
        return $sformatf("RX data=0x%02h kind=%s err=%0d%% idle=%0d",
                         data, kind.name(), baud_err_pct, idle_bits);
    endfunction
endclass

// ---- serial frame decoded from txd by the TX monitor --------------------------
class uart_frame_item extends uvm_sequence_item;
    bit       start_bit;
    bit [7:0] data;
    bit       par_bit;
    bit       stop_bit;

    `uvm_object_utils(uart_frame_item)
    function new(string name = "uart_frame_item");
        super.new(name);
    endfunction
    function string convert2string();
        return $sformatf("FRAME start=%0b data=0x%02h par=%0b stop=%0b",
                         start_bit, data, par_bit, stop_bit);
    endfunction
endclass

// ---- result presented by the receiver (rx_valid pulse) ------------------------
class uart_rx_result extends uvm_sequence_item;
    bit [7:0] data;
    bit       perr;
    bit       ferr;

    `uvm_object_utils(uart_rx_result)
    function new(string name = "uart_rx_result");
        super.new(name);
    endfunction
    function string convert2string();
        return $sformatf("RESULT data=0x%02h perr=%0b ferr=%0b", data, perr, ferr);
    endfunction
endclass
