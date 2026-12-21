`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module: systolic_axi_lite
// Description:
//   AXI4-Lite Slave wrapper around systolic_array_2x2 for Zynq-7000 PS-PL
//   integration in Vivado IP Integrator (add directly via "Add Module") and
//   AMD Vitis.
//
//   Register Map (32-bit word-aligned byte offsets):
//     0x00 : CTRL   (W)  - bit[0]=start (auto-clearing 1-cycle pulse), bit[1]=sw_rst
//     0x04 : STATUS (R)  - bit[0]=done (1 when C matrix is ready)
//     0x08 : A00    (RW) - bits[7:0] = a00
//     0x0C : A01    (RW) - bits[7:0] = a01
//     0x10 : A10    (RW) - bits[7:0] = a10
//     0x14 : A11    (RW) - bits[7:0] = a11
//     0x18 : B00    (RW) - bits[7:0] = b00
//     0x1C : B01    (RW) - bits[7:0] = b01
//     0x20 : B10    (RW) - bits[7:0] = b10
//     0x24 : B11    (RW) - bits[7:0] = b11
//     0x28 : C00    (R)  - 32-bit hardware result c00
//     0x2C : C01    (R)  - 32-bit hardware result c01
//     0x30 : C10    (R)  - 32-bit hardware result c10
//     0x34 : C11    (R)  - 32-bit hardware result c11
//
// Target: Xilinx Zynq-7000 ZedBoard (Vivado, Verilog-2001)
//////////////////////////////////////////////////////////////////////////////////

module systolic_axi_lite (
    // Global Clock and Active-Low Reset
    input  wire        s_axi_aclk,
    input  wire        s_axi_aresetn,

    // Write Address Channel
    input  wire [5:0]  s_axi_awaddr,
    input  wire [2:0]  s_axi_awprot,
    input  wire        s_axi_awvalid,
    output wire        s_axi_awready,

    // Write Data Channel
    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output wire        s_axi_wready,

    // Write Response Channel
    output wire [1:0]  s_axi_bresp,
    output wire        s_axi_bvalid,
    input  wire        s_axi_bready,

    // Read Address Channel
    input  wire [5:0]  s_axi_araddr,
    input  wire [2:0]  s_axi_arprot,
    input  wire        s_axi_arvalid,
    output wire        s_axi_arready,

    // Read Data Channel
    output wire [31:0] s_axi_rdata,
    output wire [1:0]  s_axi_rresp,
    output wire        s_axi_rvalid,
    input  wire        s_axi_rready
);

    // AXI4-Lite internal handshake registers
    reg [5:0]  axi_awaddr;
    reg        axi_awready;
    reg        axi_wready;
    reg [1:0]  axi_bresp;
    reg        axi_bvalid;
    reg [5:0]  axi_araddr;
    reg        axi_arready;
    reg [31:0] axi_rdata;
    reg [1:0]  axi_rresp;
    reg        axi_rvalid;
    reg        aw_en;

    // Matrix operand registers and control pulses
    reg [7:0]  reg_a00, reg_a01, reg_a10, reg_a11;
    reg [7:0]  reg_b00, reg_b01, reg_b10, reg_b11;
    reg        start_pulse;
    reg        sw_rst_pulse;

    // Systolic array outputs
    wire [31:0] c00, c01, c10, c11;
    wire        done;
    wire        array_rst;

    wire        slv_reg_wren;
    wire        slv_reg_rden;
    reg  [31:0] reg_data_out;

    // Output assignments
    assign s_axi_awready = axi_awready;
    assign s_axi_wready  = axi_wready;
    assign s_axi_bresp   = axi_bresp;
    assign s_axi_bvalid  = axi_bvalid;
    assign s_axi_arready = axi_arready;
    assign s_axi_rdata   = axi_rdata;
    assign s_axi_rresp   = axi_rresp;
    assign s_axi_rvalid  = axi_rvalid;

    assign array_rst = (~s_axi_aresetn) | sw_rst_pulse;

    // -------------------------------------------------------------------------
    // AXI4-Lite Write Address & Write Data Handshake
    // -------------------------------------------------------------------------
    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            axi_awready <= 1'b0;
            axi_wready  <= 1'b0;
            axi_awaddr  <= 6'd0;
            aw_en       <= 1'b1;
        end else begin
            if (~axi_awready && s_axi_awvalid && s_axi_wvalid && aw_en) begin
                axi_awready <= 1'b1;
                axi_wready  <= 1'b1;
                axi_awaddr  <= s_axi_awaddr;
                aw_en       <= 1'b0;
            end else if (s_axi_bready && axi_bvalid) begin
                axi_awready <= 1'b0;
                axi_wready  <= 1'b0;
                aw_en       <= 1'b1;
            end else begin
                axi_awready <= 1'b0;
                axi_wready  <= 1'b0;
            end
        end
    end

    assign slv_reg_wren = axi_wready && s_axi_wvalid && axi_awready && s_axi_awvalid;

    // -------------------------------------------------------------------------
    // Register Writes (Matrices A, B, and Self-Clearing Start/Reset Pulses)
    // -------------------------------------------------------------------------
    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            reg_a00      <= 8'd0;
            reg_a01      <= 8'd0;
            reg_a10      <= 8'd0;
            reg_a11      <= 8'd0;
            reg_b00      <= 8'd0;
            reg_b01      <= 8'd0;
            reg_b10      <= 8'd0;
            reg_b11      <= 8'd0;
            start_pulse  <= 1'b0;
            sw_rst_pulse <= 1'b0;
        end else begin
            // Default: 1-cycle pulses auto-clear after one clock
            start_pulse  <= 1'b0;
            sw_rst_pulse <= 1'b0;

            if (slv_reg_wren && s_axi_wstrb[0]) begin
                case (axi_awaddr[5:2])
                    4'h0: begin
                        start_pulse  <= s_axi_wdata[0];
                        sw_rst_pulse <= s_axi_wdata[1];
                    end
                    4'h2: reg_a00 <= s_axi_wdata[7:0];
                    4'h3: reg_a01 <= s_axi_wdata[7:0];
                    4'h4: reg_a10 <= s_axi_wdata[7:0];
                    4'h5: reg_a11 <= s_axi_wdata[7:0];
                    4'h6: reg_b00 <= s_axi_wdata[7:0];
                    4'h7: reg_b01 <= s_axi_wdata[7:0];
                    4'h8: reg_b10 <= s_axi_wdata[7:0];
                    4'h9: reg_b11 <= s_axi_wdata[7:0];
                    default: ; // Read-only or unmapped registers
                endcase
            end
        end
    end

    // -------------------------------------------------------------------------
    // AXI4-Lite Write Response Channel
    // -------------------------------------------------------------------------
    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            axi_bvalid <= 1'b0;
            axi_bresp  <= 2'b00;
        end else begin
            if (axi_awready && s_axi_awvalid && ~axi_bvalid && axi_wready && s_axi_wvalid) begin
                axi_bvalid <= 1'b1;
                axi_bresp  <= 2'b00; // OKAY
            end else if (s_axi_bready && axi_bvalid) begin
                axi_bvalid <= 1'b0;
            end
        end
    end

    // -------------------------------------------------------------------------
    // AXI4-Lite Read Address & Read Data Channels
    // -------------------------------------------------------------------------
    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            axi_arready <= 1'b0;
            axi_araddr  <= 6'd0;
        end else begin
            if (~axi_arready && s_axi_arvalid) begin
                axi_arready <= 1'b1;
                axi_araddr  <= s_axi_araddr;
            end else begin
                axi_arready <= 1'b0;
            end
        end
    end

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            axi_rvalid <= 1'b0;
            axi_rresp  <= 2'b00;
        end else begin
            if (axi_arready && s_axi_arvalid && ~axi_rvalid) begin
                axi_rvalid <= 1'b1;
                axi_rresp  <= 2'b00; // OKAY
            end else if (axi_rvalid && s_axi_rready) begin
                axi_rvalid <= 1'b0;
            end
        end
    end

    assign slv_reg_rden = axi_arready && s_axi_arvalid && ~axi_rvalid;

    always @(*) begin
        case (axi_araddr[5:2])
            4'h0: reg_data_out = 32'd0;
            4'h1: reg_data_out = {31'd0, done};
            4'h2: reg_data_out = {24'd0, reg_a00};
            4'h3: reg_data_out = {24'd0, reg_a01};
            4'h4: reg_data_out = {24'd0, reg_a10};
            4'h5: reg_data_out = {24'd0, reg_a11};
            4'h6: reg_data_out = {24'd0, reg_b00};
            4'h7: reg_data_out = {24'd0, reg_b01};
            4'h8: reg_data_out = {24'd0, reg_b10};
            4'h9: reg_data_out = {24'd0, reg_b11};
            4'hA: reg_data_out = c00;
            4'hB: reg_data_out = c01;
            4'hC: reg_data_out = c10;
            4'hD: reg_data_out = c11;
            default: reg_data_out = 32'd0;
        endcase
    end

    always @(posedge s_axi_aclk) begin
        if (!s_axi_aresetn) begin
            axi_rdata <= 32'd0;
        end else if (slv_reg_rden) begin
            axi_rdata <= reg_data_out;
        end
    end

    // -------------------------------------------------------------------------
    // 2x2 Systolic Array Instance (PL Hardware Accelerator)
    // -------------------------------------------------------------------------
    systolic_array_2x2 #(
        .DATA_WIDTH (8),
        .ACC_WIDTH  (32)
    ) u_systolic_array (
        .clk   (s_axi_aclk),
        .rst   (array_rst),
        .start (start_pulse),
        .a00   (reg_a00),
        .a01   (reg_a01),
        .a10   (reg_a10),
        .a11   (reg_a11),
        .b00   (reg_b00),
        .b01   (reg_b01),
        .b10   (reg_b10),
        .b11   (reg_b11),
        .c00   (c00),
        .c01   (c01),
        .c10   (c10),
        .c11   (c11),
        .done  (done)
    );

endmodule
