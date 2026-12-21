`timescale 1ns / 1ps

module systolic_array_2x2 #(
    parameter DATA_WIDTH = 8,
    parameter ACC_WIDTH  = 32
) (
    input  wire                  clk,   // System clock
    input  wire                  rst,   // Synchronous active-high reset
    input  wire                  start, // Pulse high for 1 cycle to start C = A * B

    // Matrix A inputs (row-major: row, col)
    input  wire [DATA_WIDTH-1:0] a00,
    input  wire [DATA_WIDTH-1:0] a01,
    input  wire [DATA_WIDTH-1:0] a10,
    input  wire [DATA_WIDTH-1:0] a11,

    // Matrix B inputs (row-major: row, col)
    input  wire [DATA_WIDTH-1:0] b00,
    input  wire [DATA_WIDTH-1:0] b01,
    input  wire [DATA_WIDTH-1:0] b10,
    input  wire [DATA_WIDTH-1:0] b11,

    // Matrix C outputs (held steady when done = 1)
    output wire [ACC_WIDTH-1:0]  c00,
    output wire [ACC_WIDTH-1:0]  c01,
    output wire [ACC_WIDTH-1:0]  c10,
    output wire [ACC_WIDTH-1:0]  c11,

    output wire                  done   // High when computation is complete
);

    // Control signals driven by systolic_controller
    wire                  pe_en;
    wire                  pe_clear;

    // Skewed boundary inputs driven by systolic_controller
    wire [DATA_WIDTH-1:0] a_row0;
    wire [DATA_WIDTH-1:0] a_row1;
    wire [DATA_WIDTH-1:0] b_col0;
    wire [DATA_WIDTH-1:0] b_col1;

    // Inter-PE horizontal (A) and vertical (B) wires
    wire [DATA_WIDTH-1:0] a_00_to_01;
    wire [DATA_WIDTH-1:0] a_10_to_11;
    wire [DATA_WIDTH-1:0] b_00_to_10;
    wire [DATA_WIDTH-1:0] b_01_to_11;

    // Unused boundary pass-through wires from right/bottom edges
    wire [DATA_WIDTH-1:0] unused_a_01;
    wire [DATA_WIDTH-1:0] unused_a_11;
    wire [DATA_WIDTH-1:0] unused_b_10;
    wire [DATA_WIDTH-1:0] unused_b_11;

    //--------------------------------------------------------------------------
    // Controller / FSM Instantiation
    //--------------------------------------------------------------------------
    systolic_controller #(
        .DATA_WIDTH (DATA_WIDTH)
    ) u_controller (
        .clk      (clk),
        .rst      (rst),
        .start    (start),
        .a00      (a00),
        .a01      (a01),
        .a10      (a10),
        .a11      (a11),
        .b00      (b00),
        .b01      (b01),
        .b10      (b10),
        .b11      (b11),
        .pe_en    (pe_en),
        .pe_clear (pe_clear),
        .done     (done),
        .a_row0   (a_row0),
        .a_row1   (a_row1),
        .b_col0   (b_col0),
        .b_col1   (b_col1)
    );

    //--------------------------------------------------------------------------
    // 2x2 Processing Element (PE) Array Instantiation
    //--------------------------------------------------------------------------
    pe #(
        .DATA_WIDTH (DATA_WIDTH),
        .ACC_WIDTH  (ACC_WIDTH)
    ) PE00 (
        .clk       (clk),
        .rst       (rst),
        .en        (pe_en),
        .clear_acc (pe_clear),
        .a_in      (a_row0),
        .b_in      (b_col0),
        .a_out     (a_00_to_01),
        .b_out     (b_00_to_10),
        .c_out     (c00)
    );

    pe #(
        .DATA_WIDTH (DATA_WIDTH),
        .ACC_WIDTH  (ACC_WIDTH)
    ) PE01 (
        .clk       (clk),
        .rst       (rst),
        .en        (pe_en),
        .clear_acc (pe_clear),
        .a_in      (a_00_to_01),
        .b_in      (b_col1),
        .a_out     (unused_a_01),
        .b_out     (b_01_to_11),
        .c_out     (c01)
    );

    pe #(
        .DATA_WIDTH (DATA_WIDTH),
        .ACC_WIDTH  (ACC_WIDTH)
    ) PE10 (
        .clk       (clk),
        .rst       (rst),
        .en        (pe_en),
        .clear_acc (pe_clear),
        .a_in      (a_row1),
        .b_in      (b_00_to_10),
        .a_out     (a_10_to_11),
        .b_out     (unused_b_10),
        .c_out     (c10)
    );

    pe #(
        .DATA_WIDTH (DATA_WIDTH),
        .ACC_WIDTH  (ACC_WIDTH)
    ) PE11 (
        .clk       (clk),
        .rst       (rst),
        .en        (pe_en),
        .clear_acc (pe_clear),
        .a_in      (a_10_to_11),
        .b_in      (b_01_to_11),
        .a_out     (unused_a_11),
        .b_out     (unused_b_11),
        .c_out     (c11)
    );

endmodule
