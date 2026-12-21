`timescale 1ns / 1ps

module systolic_controller #(
    parameter DATA_WIDTH = 8
) (
    input  wire                  clk,      // System clock
    input  wire                  rst,      // Synchronous active-high reset
    input  wire                  start,    // Pulse high to start C = A * B

    // Matrix A inputs (row-major)
    input  wire [DATA_WIDTH-1:0] a00,
    input  wire [DATA_WIDTH-1:0] a01,
    input  wire [DATA_WIDTH-1:0] a10,
    input  wire [DATA_WIDTH-1:0] a11,

    // Matrix B inputs (row-major)
    input  wire [DATA_WIDTH-1:0] b00,
    input  wire [DATA_WIDTH-1:0] b01,
    input  wire [DATA_WIDTH-1:0] b10,
    input  wire [DATA_WIDTH-1:0] b11,

    // Control signals to PEs
    output reg                   pe_en,    // Enable PE MAC and forwarding
    output reg                   pe_clear, // Clear PE registers before a run
    output wire                  done,     // High when computation is complete

    // Skewed boundary feeds into the 2x2 PE array
    output reg  [DATA_WIDTH-1:0] a_row0,
    output reg  [DATA_WIDTH-1:0] a_row1,
    output reg  [DATA_WIDTH-1:0] b_col0,
    output reg  [DATA_WIDTH-1:0] b_col1
);

    // 3-state FSM encoding
    localparam [1:0] IDLE    = 2'd0;
    localparam [1:0] COMPUTE = 2'd1;
    localparam [1:0] DONE    = 2'd2;

    reg [1:0] state;
    reg [1:0] cycle_cnt; // Tracks T1 (0) through T4 (3)

    // Assert done whenever the FSM is in the DONE state
    assign done = (state == DONE);

    //--------------------------------------------------------------------------
    // FSM State & Cycle Counter Sequential Logic
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (rst) begin
            state     <= IDLE;
            cycle_cnt <= 2'd0;
        end else begin
            case (state)
                IDLE: begin
                    if (start) begin
                        state     <= COMPUTE;
                        cycle_cnt <= 2'd0;
                    end
                end

                COMPUTE: begin
                    if (cycle_cnt == 2'd3) begin
                        state     <= DONE;
                        cycle_cnt <= 2'd0;
                    end else begin
                        cycle_cnt <= cycle_cnt + 2'd1;
                    end
                end

                DONE: begin
                    // Hold outputs steady until a new start pulse arrives
                    if (start) begin
                        state     <= COMPUTE;
                        cycle_cnt <= 2'd0;
                    end
                end

                default: begin
                    state     <= IDLE;
                    cycle_cnt <= 2'd0;
                end
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // Combinational Input Skewing & PE Control Logic
    //--------------------------------------------------------------------------
    always @(*) begin
        // Safe defaults to prevent inferred latches
        pe_en    = 1'b0;
        pe_clear = 1'b0;
        a_row0   = {DATA_WIDTH{1'b0}};
        a_row1   = {DATA_WIDTH{1'b0}};
        b_col0   = {DATA_WIDTH{1'b0}};
        b_col1   = {DATA_WIDTH{1'b0}};

        case (state)
            IDLE, DONE: begin
                // Clear PE accumulators and pipeline regs on start edge
                if (start) begin
                    pe_clear = 1'b1;
                end
            end

            COMPUTE: begin
                pe_en = 1'b1;
                case (cycle_cnt)
                    2'd0: begin // T1
                        a_row0 = a00;
                        a_row1 = {DATA_WIDTH{1'b0}};
                        b_col0 = b00;
                        b_col1 = {DATA_WIDTH{1'b0}};
                    end
                    2'd1: begin // T2
                        a_row0 = a01;
                        a_row1 = a10;
                        b_col0 = b10;
                        b_col1 = b01;
                    end
                    2'd2: begin // T3
                        a_row0 = {DATA_WIDTH{1'b0}};
                        a_row1 = a11;
                        b_col0 = {DATA_WIDTH{1'b0}};
                        b_col1 = b11;
                    end
                    2'd3: begin // T4 (Flush)
                        a_row0 = {DATA_WIDTH{1'b0}};
                        a_row1 = {DATA_WIDTH{1'b0}};
                        b_col0 = {DATA_WIDTH{1'b0}};
                        b_col1 = {DATA_WIDTH{1'b0}};
                    end
                endcase
            end

            default: begin
                pe_en    = 1'b0;
                pe_clear = 1'b0;
            end
        endcase
    end

endmodule
