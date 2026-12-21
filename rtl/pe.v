`timescale 1ns / 1ps

module pe #(
    parameter DATA_WIDTH = 8,
    parameter ACC_WIDTH  = 32
) (
    input  wire                  clk,       // System clock
    input  wire                  rst,       // Synchronous active-high reset
    input  wire                  en,        // Enable MAC and pass-through
    input  wire                  clear_acc, // Synchronous clear for new matrix run
    input  wire [DATA_WIDTH-1:0] a_in,      // Matrix A operand from left
    input  wire [DATA_WIDTH-1:0] b_in,      // Matrix B operand from top
    output reg  [DATA_WIDTH-1:0] a_out,     // Matrix A operand passed right
    output reg  [DATA_WIDTH-1:0] b_out,     // Matrix B operand passed down
    output reg  [ACC_WIDTH-1:0]  c_out      // Accumulated output stationary sum
);

    always @(posedge clk) begin
        if (rst) begin
            a_out <= {DATA_WIDTH{1'b0}};
            b_out <= {DATA_WIDTH{1'b0}};
            c_out <= {ACC_WIDTH{1'b0}};
        end else if (clear_acc) begin
            a_out <= {DATA_WIDTH{1'b0}};
            b_out <= {DATA_WIDTH{1'b0}};
            c_out <= {ACC_WIDTH{1'b0}};
        end else if (en) begin
            // Multiply directly before registering and accumulate into c_out
            c_out <= c_out + (a_in * b_in);

            // 1-cycle neighbor pass-through
            a_out <= a_in;
            b_out <= b_in;
        end
    end

endmodule
