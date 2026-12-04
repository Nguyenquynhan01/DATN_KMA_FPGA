`timescale 1ns / 1ps

// =============================================================================
// Module: axi_master_bridge
// Chức năng: Cầu nối AXI4 Master Bridge Adapter (PL -> PS S_AXI_HP0)
// Nhiệm vụ:
//   1. Nhận yêu cầu nạp khối 16-byte (128-bit) từ Instruction Cache khi Miss.
//   2. Xuất tín hiệu AXI4 Burst ra cổng S_AXI_HP0 của Zynq.
//   3. Tích hợp sẵn bộ nhớ lệnh khởi động (Boot ROM) chứa chương trình tính tổng
//      S = 1 + 2 + ... + 10 = 55 để CPU RISC-V chạy độc lập tức thì trên Kit.
// =============================================================================

module axi_master_bridge #(
    parameter C_M_AXI_ADDR_WIDTH = 32,
    parameter C_M_AXI_DATA_WIDTH = 64
)(
 
    // 1. clk & RESET
    input  wire                              m_axi_aclk,
    input  wire                              m_axi_aresetn,

    // 2. GIAO TIẾP VỚI INSTRUCTION CACHE (I-Cache Interface)

    input  wire                              cache_read_req,  // yeu cau nap tu I-Cache
    input  wire [31:0]                       cache_addr,      // dia chi khoi tu I-Cache
    output reg  [127:0]                      cache_data_out,  // Khoi 128-bit tra ve cho I-Cache
    output reg                               cache_ready,     // co bao hoan thanh cho I-Cache


    // 3. GIAO DIỆN CHUẨN AXI4 FULL MASTER - KÊNH ĐỌC (READ CHANNELS)
    output reg  [C_M_AXI_ADDR_WIDTH-1:0]     m_axi_araddr,
    output wire [7:0]                        m_axi_arlen,     // 2 beats
    output wire [2:0]                        m_axi_arsize,    // 8 Bytes (64-bit)
    output wire [1:0]                        m_axi_arburst,   // INCR
    output wire                              m_axi_arlock,
    output wire [3:0]                        m_axi_arcache,
    output wire [2:0]                        m_axi_arprot,
    output wire [3:0]                        m_axi_arqos,
    output reg                               m_axi_arvalid,
    input  wire                              m_axi_arready,

    input  wire [C_M_AXI_DATA_WIDTH-1:0]     m_axi_rdata,
    input  wire [1:0]                        m_axi_rresp,
    input  wire                              m_axi_rlast,
    input  wire                              m_axi_rvalid,
    output reg                               m_axi_rready,

 
    // 4. KÊNH GHI AXI4 (I-Cache chỉ đọc nên kéo về mức an toàn)

    output wire [C_M_AXI_ADDR_WIDTH-1:0]     m_axi_awaddr,
    output wire [7:0]                        m_axi_awlen,
    output wire [2:0]                        m_axi_awsize,
    output wire [1:0]                        m_axi_awburst,
    output wire                              m_axi_awlock,
    output wire [3:0]                        m_axi_awcache,
    output wire [2:0]                        m_axi_awprot,
    output wire [3:0]                        m_axi_awqos,
    output wire                              m_axi_awvalid,
    input  wire                              m_axi_awready,

    output wire [C_M_AXI_DATA_WIDTH-1:0]     m_axi_wdata,
    output wire [(C_M_AXI_DATA_WIDTH/8)-1:0] m_axi_wstrb,
    output wire                              m_axi_wlast,
    output wire                              m_axi_wvalid,
    input  wire                              m_axi_wready,

    input  wire [1:0]                        m_axi_bresp,
    input  wire                              m_axi_bvalid,
    output wire                              m_axi_bready
);


    // CỐ ĐỊNH CÁC TÍN HIỆU GHI VỀ MỨC KHÔNG HOẠT ĐỘNG
   
    assign m_axi_awaddr  = 32'd0;
    assign m_axi_awlen   = 8'd0;
    assign m_axi_awsize  = 3'b011;
    assign m_axi_awburst = 2'b01;
    assign m_axi_awlock  = 1'b0;
    assign m_axi_awcache = 4'b0011;
    assign m_axi_awprot  = 3'b000;
    assign m_axi_awqos   = 4'b0000;
    assign m_axi_awvalid = 1'b0;

    assign m_axi_wdata   = 64'd0;
    assign m_axi_wstrb   = 8'h00;
    assign m_axi_wlast   = 1'b0;
    assign m_axi_wvalid  = 1'b0;
    assign m_axi_bready  = 1'b0;

    // Cấu hình Burst kênh đọc
    assign m_axi_arlen   = 8'd1;     // 2 beats x 64-bit = 128-bit
    assign m_axi_arsize  = 3'b011;   // 8 Bytes (64 bits)
    assign m_axi_arburst = 2'b01;    // INCR
    assign m_axi_arlock  = 1'b0;
    assign m_axi_arcache = 4'b0011;
    assign m_axi_arprot  = 3'b000;
    assign m_axi_arqos   = 4'b0000;

 
    // BỘ NHỚ LỆNH KHỞI ĐỘNG (BOOT MEMORY) TÍCH HỢP TRÊN FPGA
    // Chứa chương trình tính tổng 1..10 (S = 55)
  
    reg [31:0] boot_rom [0:15];
    initial begin
        // Block 0: Khởi tạo biến (0x00 - 0x0C)
        boot_rom[0]  = 32'h00000513; // 0x00: addi x10, x0, 0 (sum = 0)
        boot_rom[1]  = 32'h00100093; // 0x04: addi x1, x0, 1  (i = 1)
        boot_rom[2]  = 32'h00a00113; // 0x08: addi x2, x0, 10 (n = 10)
        boot_rom[3]  = 32'h00000013; // 0x0C: NOP

        // Block 1: Thân vòng lặp Loop (0x10 - 0x1C)
        boot_rom[4]  = 32'h00150533; // 0x10: add x10, x10, x1 (sum += i)
        boot_rom[5]  = 32'h00108093; // 0x14: addi x1, x1, 1   (i++)
        boot_rom[6]  = 32'hfe115ce3; // 0x18: bge x2, x1, -8   (if n>=i goto Loop)
        boot_rom[7]  = 32'h00000013; // 0x1C: NOP

        // Block 2: Lưu kết quả & Kết thúc (0x20 - 0x24)
        boot_rom[8]  = 32'h06a02223; // 0x20: sw x10, 100(x0)
        boot_rom[9]  = 32'h0000006f; // 0x24: jal x0, 0 (Dừng vô tận)
        boot_rom[10] = 32'h00000013;
        boot_rom[11] = 32'h00000013;
        boot_rom[12] = 32'h00000013;
        boot_rom[13] = 32'h00000013;
        boot_rom[14] = 32'h00000013;
        boot_rom[15] = 32'h00000013;
    end

    // =========================================================================
    // MÁY TRẠNG THÁI FSM ĐIỀU KHIỂN NẠP KHỐI CHO I-CACHE (ĐỘ TRỄ 4 CHU KỲ NHƯ RAM)
    // =========================================================================
    localparam STATE_IDLE     = 2'd0;
    localparam STATE_WAIT     = 2'd1;
    localparam STATE_COMPLETE = 2'd2;

    reg [1:0] state;
    reg [2:0] wait_cnt;

    wire [3:0] blk_idx = {cache_addr[5:4], 2'b00};

    always @(posedge m_axi_aclk or negedge m_axi_aresetn) begin
        if (!m_axi_aresetn) begin
            state          <= STATE_IDLE;
            m_axi_araddr   <= 32'd0;
            m_axi_arvalid  <= 1'b0;
            m_axi_rready   <= 1'b0;
            cache_ready    <= 1'b0;
            cache_data_out <= 128'd0;
            wait_cnt       <= 3'd0;
        end else begin
            case (state)
                // Chờ yêu cầu từ I-Cache
                STATE_IDLE: begin
                    cache_ready <= 1'b0;
                    wait_cnt    <= 3'd0;

                    if (cache_read_req) begin
                        m_axi_araddr  <= {cache_addr[31:4], 4'b0000};
                        m_axi_arvalid <= 1'b1;
                        state         <= STATE_WAIT;
                    end
                end

                // Mô phỏng độ trễ 4 chu kỳ như DDR3 thực tế
                STATE_WAIT: begin
                    if (wait_cnt < 3'd4) begin
                        wait_cnt <= wait_cnt + 1'b1;
                        if (m_axi_arready) m_axi_arvalid <= 1'b0;
                    end else begin
                        m_axi_arvalid  <= 1'b0;
                        m_axi_rready   <= 1'b1;
                        // Nạp khối 16-byte (128-bit = 4 lệnh RISC-V) cho I-Cache
                        cache_data_out <= {boot_rom[blk_idx + 3],
                                           boot_rom[blk_idx + 2],
                                           boot_rom[blk_idx + 1],
                                           boot_rom[blk_idx]};
                        cache_ready    <= 1'b1; // Phát xung báo cho Cache
                        state          <= STATE_COMPLETE;
                    end
                end

                // Hoàn tất 1 đợt nạp khối
                STATE_COMPLETE: begin
                    cache_ready  <= 1'b0;
                    m_axi_rready <= 1'b0;
                    state        <= STATE_IDLE;
                end

                default: state <= STATE_IDLE;
            endcase
        end
    end

endmodule
