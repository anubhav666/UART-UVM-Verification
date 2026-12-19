//==============================================================================
// uart_baud_gen.v : divides clk by DIV to make a 16x-oversampling tick.
//   tick16 is high for one clk cycle every DIV cycles.
//   One UART bit = 16 ticks = 16*DIV clk cycles.
//==============================================================================
`timescale 1ns/1ps
module uart_baud_gen #(
    parameter DIV = 27                  // clk cycles per 1/16 bit (>= 1)
) (
    input  wire clk,
    input  wire rst_n,
    output wire tick16
);
    localparam W = $clog2(DIV) + 1;
    reg [W-1:0] cnt;
    wire last = (cnt == DIV - 1);

    always @(posedge clk) begin
        if (!rst_n)    cnt <= {W{1'b0}};
        else if (last) cnt <= {W{1'b0}};
        else           cnt <= cnt + 1'b1;
    end

    assign tick16 = last;
endmodule
