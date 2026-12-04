`timescale 1ns / 1ps

// =============================================================================
// Module: axi_slave_mem
// Chức năng: Mô hình hóa bộ nhớ AXI4 Slave (Giả lập Zynq HP0 & RAM DDR3)
// Nhiệm vụ:
//   1. Bắt tay kênh đọc AXI4 (ARVALID / ARREADY).
//   2. Mô phỏng độ trễ truy xuất DDR3 thực tế (mặc định 4 chu kỳ clock).
//   3. Trả về luồng dữ liệu Burst 2 beats x 64-bit = 128-bit (RVALID, RDATA, RLAST).
// =============================================================================

 module axi_slave_mem #(
    parameter C_S_AXI_ADDR_WIDTH = 32,
    parameter C_S_AXI_DATA_WIDTH = 64,
    parameter READ_LATENCY       = 4
)(
    input  wire                              s_axi_aclk,
    input  wire                              s_axi_aresetn,

    // Kênh địa chỉ đọc (AR)
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]     s_axi_araddr,
    input  wire [7:0]                        s_axi_arlen,
    input  wire [2:0]                        s_axi_arsize,
    input  wire [1:0]                        s_axi_arburst,
    input  wire                              s_axi_arlock,
    input  wire [3:0]                        s_axi_arcache,
    input  wire [2:0]                        s_axi_arprot,
    input  wire [3:0]                        s_axi_arqos,
    input  wire                              s_axi_arvalid,
    output reg                               s_axi_arready,

    // Kênh dữ liệu đọc (R)
    output reg  [C_S_AXI_DATA_WIDTH-1:0]     s_axi_rdata,
    output wire [1:0]                        s_axi_rresp,
    output reg                               s_axi_rlast,
    output reg                               s_axi_rvalid,
    input  wire                              s_axi_rready,

    // Kênh ghi (AW, W, B)
    input  wire [C_S_AXI_ADDR_WIDTH-1:0]     s_axi_awaddr,
    input  wire [7:0]                        s_axi_awlen,
    input  wire [2:0]                        s_axi_awsize,
    input  wire [1:0]                        s_axi_awburst,
    input  wire                              s_axi_awlock,
    input  wire [3:0]                        s_axi_awcache,
    input  wire [2:0]                        s_axi_awprot,
    input  wire [3:0]                        s_axi_awqos,
    input  wire                              s_axi_awvalid,
    output wire                              s_axi_awready,

    input  wire [C_S_AXI_DATA_WIDTH-1:0]     s_axi_wdata,
    input  wire [(C_S_AXI_DATA_WIDTH/8)-1:0] s_axi_wstrb,
    input  wire                              s_axi_wlast,
    input  wire                              s_axi_wvalid,
    output wire                              s_axi_wready,

    output wire [1:0]                        s_axi_bresp,
    output wire                              s_axi_bvalid,
    input  wire                              s_axi_bready
);

    // Mảng bộ nhớ 1024 từ 32-bit (4KB)
    reg [31:0] mem_array [0:1023];

    integer i;
    initial begin
        for (i = 0; i < 1024; i = i + 1) begin
            mem_array[i] = 32'h00000013; // Mặc định NOP
        end
    end

    // Phản hồi kênh ghi mặc định
    assign s_axi_rresp   = 2'b00; // OKAY
    assign s_axi_awready = 1'b1;
    assign s_axi_wready  = 1'b1;
    assign s_axi_bresp   = 2'b00; // OKAY
    assign s_axi_bvalid  = 1'b0;

    // FSM điều khiển kênh đọc
    localparam S_IDLE    = 2'd0;
    localparam S_LATENCY = 2'd1;
    localparam S_DATA    = 2'd2;

    reg [1:0]  state;
    reg [3:0]  latency_cnt;
    reg [31:0] latched_addr;
    reg [7:0]  latched_len;
    reg [7:0]  beat_idx;

    wire [9:0] base_word = latched_addr[11:2];
    wire [9:0] word_0    = base_word + (beat_idx * 2);
    wire [9:0] word_1    = word_0 + 1'b1;

    always @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            state         <= S_IDLE;
            s_axi_arready <= 1'b1;
            s_axi_rvalid  <= 1'b0;
            s_axi_rlast   <= 1'b0;
            s_axi_rdata   <= 64'd0;
            latency_cnt   <= 4'd0;
            latched_addr  <= 32'd0;
            latched_len   <= 8'd0;
            beat_idx      <= 8'd0;
        end else begin
            case (state)
                S_IDLE: begin
                    s_axi_rvalid  <= 1'b0;
                    s_axi_rlast   <= 1'b0;
                    s_axi_arready <= 1'b1;
                    beat_idx      <= 8'd0;

                    if (s_axi_arvalid && s_axi_arready) begin
                        latched_addr  <= s_axi_araddr;
                        latched_len   <= s_axi_arlen;
                        s_axi_arready <= 1'b0;
                        latency_cnt   <= 4'd0;
                        state         <= S_LATENCY;
                    end
                end

                S_LATENCY: begin
                    if (latency_cnt < (READ_LATENCY - 1)) begin
                        latency_cnt <= latency_cnt + 1'b1;
                    end else begin
                        state        <= S_DATA;
                        s_axi_rvalid <= 1'b1;
                        s_axi_rdata  <= {mem_array[base_word + 1'b1], mem_array[base_word]};
                        s_axi_rlast  <= (latched_len == 8'd0);
                    end
                end

                S_DATA: begin
                    if (s_axi_rvalid && s_axi_rready) begin
                        if (beat_idx < latched_len) begin
                            beat_idx    <= beat_idx + 1'b1;
                            s_axi_rdata <= {mem_array[base_word + ((beat_idx + 1'b1) * 2) + 1'b1],
                                            mem_array[base_word + ((beat_idx + 1'b1) * 2)]};
                            s_axi_rlast <= ((beat_idx + 1'b1) == latched_len);
                        end else begin
                            s_axi_rvalid  <= 1'b0;
                            s_axi_rlast   <= 1'b0;
                            s_axi_arready <= 1'b1;
                            state         <= S_IDLE;
                        end
                    end
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule

