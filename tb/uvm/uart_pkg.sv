//==============================================================================
// uart_pkg.sv : all UVM classes of the UART verification environment
//==============================================================================
package uart_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    `include "uart_cfg.svh"
    `include "uart_items.svh"
    `include "uart_tx_agent.svh"
    `include "uart_rx_agent.svh"
    `include "uart_scoreboard.svh"
    `include "uart_coverage.svh"
    `include "uart_env.svh"
    `include "uart_sequences.svh"
    `include "uart_tests.svh"
endpackage
