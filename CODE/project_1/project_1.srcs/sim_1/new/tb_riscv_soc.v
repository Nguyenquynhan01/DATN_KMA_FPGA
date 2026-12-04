`timescale 1ns / 1ps

// =============================================================================
// Module: tb_riscv_soc
// Chức năng: Testbench so sánh toàn diện 2 chế độ:
//   PHẦN 1: KHI CÓ I-CACHE 4KB (cache_enable = 1)
//   PHẦN 2: KHI KHÔNG CÓ I-CACHE (cache_enable = 0 - Bypass đọc trực tiếp RAM)
// =============================================================================

module tb_riscv_soc();

    reg clk;
    reg reset_n;
    reg cache_enable;

    // Tín hiệu Debug & Giám sát hiệu năng từ SoC Top
    wire [31:0] debug_pc;
    wire [31:0] debug_reg_x10;
    wire [31:0] cycle_count;
    wire [31:0] inst_count;
    wire [31:0] cache_hit_count;
    wire [31:0] cache_miss_count;

    // Bus kết nối AXI4 giữa SoC Top và AXI Slave RAM
    wire [31:0] m_axi_araddr;
    wire [7:0]  m_axi_arlen;
    wire [2:0]  m_axi_arsize;
    wire [1:0]  m_axi_arburst;
    wire        m_axi_arlock;
    wire [3:0]  m_axi_arcache;
    wire [2:0]  m_axi_arprot;
    wire [3:0]  m_axi_arqos;
    wire        m_axi_arvalid;
    wire        m_axi_arready;

    wire [63:0] m_axi_rdata;
    wire [1:0]  m_axi_rresp;
    wire        m_axi_rlast;
    wire        m_axi_rvalid;
    wire        m_axi_rready;

    wire [31:0] m_axi_awaddr;
    wire [7:0]  m_axi_awlen;
    wire [2:0]  m_axi_awsize;
    wire [1:0]  m_axi_awburst;
    wire        m_axi_awlock;
    wire [3:0]  m_axi_awcache;
    wire [2:0]  m_axi_awprot;
    wire [3:0]  m_axi_awqos;
    wire        m_axi_awvalid;
    wire        m_axi_awready;

    wire [63:0] m_axi_wdata;
    wire [7:0]  m_axi_wstrb;
    wire        m_axi_wlast;
    wire        m_axi_wvalid;
    wire        m_axi_wready;

    wire [1:0]  m_axi_bresp;
    wire        m_axi_bvalid;
    wire        m_axi_bready;

    // =========================================================================
    // 1. KHỞI TẠO MODULE SOC TOP
    // =========================================================================
    riscv_soc_top u_soc (
        .clk              (clk),
        .reset_n          (reset_n),
        .cache_enable     (cache_enable),
        .debug_pc         (debug_pc),
        .debug_reg_x10    (debug_reg_x10),
        .cycle_count      (cycle_count),
        .inst_count       (inst_count),
        .cache_hit_count  (cache_hit_count),
        .cache_miss_count (cache_miss_count),

        // Kênh đọc AR
        .m_axi_araddr     (m_axi_araddr),
        .m_axi_arlen      (m_axi_arlen),
        .m_axi_arsize     (m_axi_arsize),
        .m_axi_arburst    (m_axi_arburst),
        .m_axi_arlock     (m_axi_arlock),
        .m_axi_arcache    (m_axi_arcache),
        .m_axi_arprot     (m_axi_arprot),
        .m_axi_arqos      (m_axi_arqos),
        .m_axi_arvalid    (m_axi_arvalid),
        .m_axi_arready    (m_axi_arready),

        // Kênh đọc R
        .m_axi_rdata      (m_axi_rdata),
        .m_axi_rresp      (m_axi_rresp),
        .m_axi_rlast      (m_axi_rlast),
        .m_axi_rvalid     (m_axi_rvalid),
        .m_axi_rready     (m_axi_rready),

        // Kênh ghi AW
        .m_axi_awaddr     (m_axi_awaddr),
        .m_axi_awlen      (m_axi_awlen),
        .m_axi_awsize     (m_axi_awsize),
        .m_axi_awburst    (m_axi_awburst),
        .m_axi_awlock     (m_axi_awlock),
        .m_axi_awcache    (m_axi_awcache),
        .m_axi_awprot     (m_axi_awprot),
        .m_axi_awqos      (m_axi_awqos),
        .m_axi_awvalid    (m_axi_awvalid),
        .m_axi_awready    (m_axi_awready),

        // Kênh ghi W
        .m_axi_wdata      (m_axi_wdata),
        .m_axi_wstrb      (m_axi_wstrb),
        .m_axi_wlast      (m_axi_wlast),
        .m_axi_wvalid     (m_axi_wvalid),
        .m_axi_wready     (m_axi_wready),

        // Kênh phản hồi B
        .m_axi_bresp      (m_axi_bresp),
        .m_axi_bvalid     (m_axi_bvalid),
        .m_axi_bready     (m_axi_bready)
    );

    // =========================================================================
    // 2. KHỞI TẠO BỘ NHỚ GIẢ LẬP AXI4 SLAVE (ĐỘ TRỄ 4 CHU KỲ NHƯ DDR3)
    // =========================================================================
    axi_slave_mem #(
        .READ_LATENCY     (4)
    ) u_axi_mem (
        .s_axi_aclk       (clk),
        .s_axi_aresetn    (reset_n),

        .s_axi_araddr     (m_axi_araddr),
        .s_axi_arlen      (m_axi_arlen),
        .s_axi_arsize     (m_axi_arsize),
        .s_axi_arburst    (m_axi_arburst),
        .s_axi_arlock     (m_axi_arlock),
        .s_axi_arcache    (m_axi_arcache),
        .s_axi_arprot     (m_axi_arprot),
        .s_axi_arqos      (m_axi_arqos),
        .s_axi_arvalid    (m_axi_arvalid),
        .s_axi_arready    (m_axi_arready),

        .s_axi_rdata      (m_axi_rdata),
        .s_axi_rresp      (m_axi_rresp),
        .s_axi_rlast      (m_axi_rlast),
        .s_axi_rvalid     (m_axi_rvalid),
        .s_axi_rready     (m_axi_rready),

        .s_axi_awaddr     (m_axi_awaddr),
        .s_axi_awlen      (m_axi_awlen),
        .s_axi_awsize     (m_axi_awsize),
        .s_axi_awburst    (m_axi_awburst),
        .s_axi_awlock     (m_axi_awlock),
        .s_axi_awcache    (m_axi_awcache),
        .s_axi_awprot     (m_axi_awprot),
        .s_axi_awqos      (m_axi_awqos),
        .s_axi_awvalid    (m_axi_awvalid),
        .s_axi_awready    (m_axi_awready),

        .s_axi_wdata      (m_axi_wdata),
        .s_axi_wstrb      (m_axi_wstrb),
        .s_axi_wlast      (m_axi_wlast),
        .s_axi_wvalid     (m_axi_wvalid),
        .s_axi_wready     (m_axi_wready),

        .s_axi_bresp      (m_axi_bresp),
        .s_axi_bvalid     (m_axi_bvalid),
        .s_axi_bready     (m_axi_bready)
    );

    // =========================================================================
    // 3. TẠO XUNG CLOCK 100MHz (CHU KỲ 10ns)
    // =========================================================================
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    // Watchdog Timeout phong chong treo vo han (Tu dong dung sau 15us)
    initial begin
        #15000;
        $display("\n[TIMEOUT] Simulation dung sau 15us de bao ve he thong!");
        $finish;
    end

    // =========================================================================
    // 4. NẠP CHƯƠNG TRÌNH HỢP NGỮ (ASSEMBLY) VÀO BỘ NHỚ RAM DDR3 AXI
    // =========================================================================
    initial begin
        // Block 0: Khởi tạo biến (0x00 - 0x0C)
        u_axi_mem.mem_array[0] = 32'h00000513; // 0x00: addi x10, x0, 0 (sum = 0)
        u_axi_mem.mem_array[1] = 32'h00100093; // 0x04: addi x1, x0, 1  (i = 1)
        u_axi_mem.mem_array[2] = 32'h00a00113; // 0x08: addi x2, x0, 10 (n = 10)
        u_axi_mem.mem_array[3] = 32'h00000013; // 0x0C: NOP

        // Block 1: Thân vòng lặp Loop (0x10 - 0x1C)
        u_axi_mem.mem_array[4] = 32'h00150533; // 0x10: add x10, x10, x1 (sum += i)
        u_axi_mem.mem_array[5] = 32'h00108093; // 0x14: addi x1, x1, 1   (i++)
        u_axi_mem.mem_array[6] = 32'hfe115ce3; // 0x18: bge x2, x1, -8   (if n>=i goto Loop)
        u_axi_mem.mem_array[7] = 32'h00000013; // 0x1C: NOP

        // Block 2: Lưu kết quả & Kết thúc (0x20 - 0x24)
        u_axi_mem.mem_array[8] = 32'h06a02223; // 0x20: sw x10, 100(x0)
        u_axi_mem.mem_array[9] = 32'h0000006f; // 0x24: jal x0, 0 (Dừng vô tận)
    end

    // =========================================================================
    // 5. KỊCH BẢN KIỂM THỬ SO SÁNH 2 CHẾ ĐỘ
    // =========================================================================
    integer c_with_cache, h_with_cache, m_with_cache, inst_count_saved;
    integer c_no_cache, h_no_cache, m_no_cache;
    real    speedup;

    initial begin
        $display("\n=================================================================");
        $display("   DO AN TOT NGHIEP: NGUYEN THI QUYNH AN                         ");
        $display("   KIEM THU SO SANH HIEU NANG: CO CACHE vs KHONG CO CACHE       ");
        $display("=================================================================\n");

        // ---------------------------------------------------------------------
        // THỬ NGHIỆM 1: CHẠY KHI CÓ I-CACHE 4KB (cache_enable = 1)
        // ---------------------------------------------------------------------
        $display("[BUOC 1] Dang thuc thi he thong KHI CO I-CACHE (cache_enable = 1)...");
        cache_enable = 1'b1;
        reset_n = 0;
        #20;
        reset_n = 1;

        // Chờ chạy xong bài toán (PC = 0x24 và a0 = 55)
        wait(debug_pc == 32'h00000024 && debug_reg_x10 == 32'd55);
        #10;
        c_with_cache     = cycle_count;
        h_with_cache     = cache_hit_count;
        m_with_cache     = cache_miss_count;
        inst_count_saved = inst_count;
        $display("   -> HOAN TAT! Chu ky = %0d, Hits = %0d, Misses = %0d\n", c_with_cache, h_with_cache, m_with_cache);

        // ---------------------------------------------------------------------
        // THỬ NGHIỆM 2: CHẠY KHI KHÔNG CÓ I-CACHE (cache_enable = 0 - BYPASS)
        // ---------------------------------------------------------------------
        $display("[BUOC 2] Dang thuc thi he thong KHI KHONG CO CACHE (cache_enable = 0)...");
        reset_n = 0;
        cache_enable = 1'b0; // TẮT CACHE
        #20;
        reset_n = 1;

        // Chờ chạy xong bài toán lần 2 (PC = 0x24 và a0 = 55)
        wait(debug_pc == 32'h00000024 && debug_reg_x10 == 32'd55);
        #10;
        c_no_cache = cycle_count;
        h_no_cache = cache_hit_count;
        m_no_cache = cache_miss_count;
        $display("   -> HOAN TAT! Chu ky = %0d, Hits = %0d, Misses = %0d\n", c_no_cache, h_no_cache, m_no_cache);

        // ---------------------------------------------------------------------
        // IN BẢNG BÁO CÁO ĐỐI SÁNH TRỰC DIỆN
        // ---------------------------------------------------------------------
        speedup = (c_no_cache * 1.0) / c_with_cache;

        $display("=================================================================");
        $display("              BANG SO SANH HIEU NANG THUC TE DO DUOC             ");
        $display("=================================================================");
        $display(" Chi so do dac                  | CO CACHE 4KB   | KHONG CO CACHE ");
        $display("--------------------------------+----------------+---------------");
        $display(" Ket qua tinh toan a0 (x10)     | %0d (Dung!)     | %0d (Dung!)   ", 55, 55);
        $display(" Tong so lenh thuc thi (Inst)   | %0d lenh        | %0d lenh      ", inst_count_saved, inst_count);
        $display(" Tong chu ky clock (Cycles)     | %0d chu ky     | %0d chu ky    ", c_with_cache, c_no_cache);
        $display(" So lan trung Cache (Hits)      | %0d lan        | %0d lan       ", h_with_cache, h_no_cache);
        $display(" So lan truot Cache (Misses)    | %0d lan        | %0d lan       ", m_with_cache, m_no_cache);
        $display(" Ty le trung Cache (Hit Rate)   | %0.2f %%        | %0.2f %%      ", (h_with_cache * 100.0) / (h_with_cache + m_with_cache), 0.0);
        $display("--------------------------------+----------------+---------------");
        $display(" => HE SO TANG TOC (SPEEDUP)   : %0.2f LAN NHANH HON!           ", speedup);
        $display(" => SO CHU KY TIET KIEM DUOC   : %0d CHU KY                     ", (c_no_cache - c_with_cache));
        $display("=================================================================\n");

        $finish;
    end

endmodule
