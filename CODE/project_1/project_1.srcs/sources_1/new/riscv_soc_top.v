`timescale 1ns / 1ps

// =============================================================================
// Module: riscv_soc_top
// Chức năng: Hệ thống RISC-V SoC tích hợp trên FPGA Zynq-7000 (PL)
// Thành phần:
//   1. CPU RISC-V 5-Stage Pipeline (RV32I Core)
//   2. Instruction Cache 4KB (Direct-Mapped, hỗ trợ Bật/Tắt Bypass)
//   3. AXI4 Master Bridge Adapter (PL Master -> PS S_AXI_HP0 Slave -> DDR3 RAM)
//   4. Data RAM cục bộ (Scratchpad 1KB cho các lệnh SW / LW)
//   5. Bộ đếm hiệu năng (Performance Counters: Cycle, Inst, Hit, Miss)
// =============================================================================

module riscv_soc_top #(
    parameter C_M_AXI_ADDR_WIDTH = 32,
    parameter C_M_AXI_DATA_WIDTH = 64
)(
    // -------------------------------------------------------------------------
    // 1. TÍN HIỆU ĐỒNG HỒ, RESET VÀ ĐIỀU KHIỂN BẬT/TẮT CACHE
    // -------------------------------------------------------------------------
    input  wire                              clk,
    input  wire                              reset_n,
    input  wire                              cache_enable,       // 1: Bật Cache, 0: Tắt Cache (Bypass)

    // -------------------------------------------------------------------------
    // 2. TÍN HIỆU GIÁM SÁT HIỆU NĂNG VÀ DEBUG (PERFORMANCE MONITORING)
    // -------------------------------------------------------------------------
    output wire [31:0]                       debug_pc,
    output wire [31:0]                       debug_reg_x10,      // Kết quả tính toán (a0/x10)
    output reg  [31:0]                       cycle_count,        // Tổng số chu kỳ clock
    output reg  [31:0]                       inst_count,         // Tổng số lệnh hoàn thành
    output reg  [31:0]                       cache_hit_count,    // Số lần trúng Cache
    output reg  [31:0]                       cache_miss_count,   // Số lần trượt Cache

    // -------------------------------------------------------------------------
    // 3. GIAO DIỆN BUS CHUẨN AXI4 FULL MASTER (KẾT NỐI SANG ZYNQ PS S_AXI_HP0)
    // -------------------------------------------------------------------------
    // Kênh địa chỉ đọc (Read Address Channel - AR)
    output wire [C_M_AXI_ADDR_WIDTH-1:0]     m_axi_araddr,
    output wire [7:0]                        m_axi_arlen,
    output wire [2:0]                        m_axi_arsize,
    output wire [1:0]                        m_axi_arburst,
    output wire                              m_axi_arlock,
    output wire [3:0]                        m_axi_arcache,
    output wire [2:0]                        m_axi_arprot,
    output wire [3:0]                        m_axi_arqos,
    output wire                              m_axi_arvalid,
    input  wire                              m_axi_arready,

    // Kênh dữ liệu đọc (Read Data Channel - R)
    input  wire [C_M_AXI_DATA_WIDTH-1:0]     m_axi_rdata,
    input  wire [1:0]                        m_axi_rresp,
    input  wire                              m_axi_rlast,
    input  wire                              m_axi_rvalid,
    output wire                              m_axi_rready,

    // Kênh địa chỉ ghi (Write Address Channel - AW)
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

    // Kênh dữ liệu ghi (Write Data Channel - W)
    output wire [C_M_AXI_DATA_WIDTH-1:0]     m_axi_wdata,
    output wire [(C_M_AXI_DATA_WIDTH/8)-1:0] m_axi_wstrb,
    output wire                              m_axi_wlast,
    output wire                              m_axi_wvalid,
    input  wire                              m_axi_wready,

    // Kênh phản hồi ghi (Write Response Channel - B)
    input  wire [1:0]                        m_axi_bresp,
    input  wire                              m_axi_bvalid,
    output wire                              m_axi_bready
);

    // =========================================================================
    // KHAI BÁO DÂY KẾT NỐI NỘI BỘ
    // =========================================================================
    wire [31:0]  cpu_pc_addr;
    wire [31:0]  cpu_inst_out;
    wire         cpu_stall;
    wire         debug_inst_retire;

    wire         cache_req;
    wire [31:0]  cache_addr;
    wire [127:0] cache_data_128;
    wire         cache_ready;

    wire         d_mem_req;
    wire         d_mem_we;
    wire [31:0]  d_mem_addr;
    wire [31:0]  d_mem_wdata;
    wire [31:0]  d_mem_rdata;
    wire         d_mem_ready;

    // =========================================================================
    // 1. KHỞI TẠO MODULE CPU RISC-V 5-STAGE PIPELINE
    // =========================================================================
    riscv_cpu u_cpu (
        .clk               (clk),
        .reset_n           (reset_n),
        .cpu_pc_addr       (cpu_pc_addr),
        .cpu_inst_in       (cpu_inst_out),
        .cpu_stall         (cpu_stall),
        .d_mem_req         (d_mem_req),
        .d_mem_we          (d_mem_we),
        .d_mem_addr        (d_mem_addr),
        .d_mem_wdata       (d_mem_wdata),
        .d_mem_rdata       (d_mem_rdata),
        .d_mem_ready       (d_mem_ready),
        .debug_pc          (debug_pc),
        .debug_reg_x10     (debug_reg_x10),
        .debug_inst_retire (debug_inst_retire)
    );

    // =========================================================================
    // 2. KHỞI TẠO MODULE INSTRUCTION CACHE (4KB DIRECT-MAPPED)
    // =========================================================================
    instruction_cache u_icache (
        .clk          (clk),
        .reset_n      (reset_n),
        .cache_enable (cache_enable),
        .cpu_pc_addr  (cpu_pc_addr),
        .cpu_inst_out (cpu_inst_out),
        .cpu_stall    (cpu_stall),
        .mem_read_req (cache_req),
        .mem_addr     (cache_addr),
        .mem_data_in  (cache_data_128),
        .mem_ready    (cache_ready)
    );

    // =========================================================================
    // 3. KHỞI TẠO MODULE AXI4 MASTER BRIDGE ADAPTER
    // =========================================================================
    axi_master_bridge #(
        .C_M_AXI_ADDR_WIDTH (C_M_AXI_ADDR_WIDTH),
        .C_M_AXI_DATA_WIDTH (C_M_AXI_DATA_WIDTH)
    ) u_axi_bridge (
        .m_axi_aclk     (clk),
        .m_axi_aresetn  (reset_n),

        .cache_read_req (cache_req),
        .cache_addr     (cache_addr),
        .cache_data_out (cache_data_128),
        .cache_ready    (cache_ready),

        .m_axi_araddr   (m_axi_araddr),
        .m_axi_arlen    (m_axi_arlen),
        .m_axi_arsize   (m_axi_arsize),
        .m_axi_arburst  (m_axi_arburst),
        .m_axi_arlock   (m_axi_arlock),
        .m_axi_arcache  (m_axi_arcache),
        .m_axi_arprot   (m_axi_arprot),
        .m_axi_arqos    (m_axi_arqos),
        .m_axi_arvalid  (m_axi_arvalid),
        .m_axi_arready  (m_axi_arready),

        .m_axi_rdata    (m_axi_rdata),
        .m_axi_rresp    (m_axi_rresp),
        .m_axi_rlast    (m_axi_rlast),
        .m_axi_rvalid   (m_axi_rvalid),
        .m_axi_rready   (m_axi_rready),

        .m_axi_awaddr   (m_axi_awaddr),
        .m_axi_awlen    (m_axi_awlen),
        .m_axi_awsize   (m_axi_awsize),
        .m_axi_awburst  (m_axi_awburst),
        .m_axi_awlock   (m_axi_awlock),
        .m_axi_awcache  (m_axi_awcache),
        .m_axi_awprot   (m_axi_awprot),
        .m_axi_awqos    (m_axi_awqos),
        .m_axi_awvalid  (m_axi_awvalid),
        .m_axi_awready  (m_axi_awready),

        .m_axi_wdata    (m_axi_wdata),
        .m_axi_wstrb    (m_axi_wstrb),
        .m_axi_wlast    (m_axi_wlast),
        .m_axi_wvalid   (m_axi_wvalid),
        .m_axi_wready   (m_axi_wready),

        .m_axi_bresp    (m_axi_bresp),
        .m_axi_bvalid   (m_axi_bvalid),
        .m_axi_bready   (m_axi_bready)
    );

    // =========================================================================
    // 4. BỘ NHỚ DỮ LIỆU CỤC BỘ (LOCAL DATA SCRATCHPAD RAM 1KB)
    // =========================================================================
    reg [31:0] d_ram [0:255];

    always @(posedge clk) begin
        if (d_mem_req && d_mem_we) begin
            d_ram[d_mem_addr[9:2]] <= d_mem_wdata;
        end
    end

    assign d_mem_rdata = d_ram[d_mem_addr[9:2]];
    assign d_mem_ready = 1'b1;

    // =========================================================================
    // 5. BỘ ĐẾM THỐNG KÊ HIỆU NĂNG (PERFORMANCE COUNTERS)
    // =========================================================================
    reg prev_stall;
    reg benchmark_done;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            benchmark_done   <= 1'b0;
            cycle_count      <= 32'd0;
            inst_count       <= 32'd0;
            cache_hit_count  <= 32'd0;
            cache_miss_count <= 32'd0;
            prev_stall       <= 1'b0;
        end else begin
            // Khi CPU thực thi xong bài toán tính tổng (a0 = 55 và tới lệnh dừng tại PC = 0x24)
            // -> Tự động chốt (freeze) bộ đếm để số chu kỳ và hits không bị tăng vô hạn
            if (debug_pc == 32'h00000024 && debug_reg_x10 == 32'd55) begin
                benchmark_done <= 1'b1;
            end

            if (!benchmark_done) begin
                cycle_count <= cycle_count + 1'b1;
                prev_stall  <= cpu_stall;

                // Đếm số lệnh hoàn tất xong tầng Write-Back
                if (debug_inst_retire) begin
                    inst_count <= inst_count + 1'b1;
                end

                // Đếm số lần Cache Miss (khi cpu_stall chuyển từ 0 lên 1)
                if (!prev_stall && cpu_stall) begin
                    cache_miss_count <= cache_miss_count + 1'b1;
                end

                // Đếm số lần Cache Hit (khi không stall và Cache đang bật)
                if (!cpu_stall && cache_enable) begin
                    cache_hit_count <= cache_hit_count + 1'b1;
                end
            end
        end
    end

endmodule
