`timescale 1ns / 1ps

// =============================================================================
// Module: tb_instruction_cache
// Chuc nang: Testbench kiem thu don le Module Instruction Cache
// =============================================================================

module tb_instruction_cache();

    // 1. Khai bao cac tin hieu ket noi
    reg         clk;
    reg         reset_n;
    reg         cache_enable;
    reg  [31:0] cpu_pc_addr;
    reg  [127:0] mem_data_in;
    reg         mem_ready;

    wire [31:0] cpu_inst_out;
    wire        cpu_stall;
    wire        mem_read_req;
    wire [31:0] mem_addr;

    // 2. Khoi tao Module I-Cache (Unit Under Test)
    instruction_cache uut (
        .clk(clk),
        .reset_n(reset_n),
        .cache_enable(cache_enable),
        .cpu_pc_addr(cpu_pc_addr),
        .cpu_inst_out(cpu_inst_out),
        .cpu_stall(cpu_stall),
        .mem_read_req(mem_read_req),
        .mem_addr(mem_addr),
        .mem_data_in(mem_data_in),
        .mem_ready(mem_ready)
    );

    // 3. Tao xung nhap Clock (Chu ky 10ns tuong duong 100MHz)
    initial begin
        clk = 0;
        forever #5 clk = ~clk; 
    end

    // Watchdog Timeout (Phong chong treo - Tu dong dung sau 5us)
    initial begin
        #5000;
        $display("\n[TIMEOUT] Simulation dung vi vuot qua thoi gian quy dinh!");
        $finish;
    end

    // 4. Task Gia lap RAM (Doi vai nhip roi tra 16 Bytes len)
    task simulate_memory;
        input [127:0] block_data_to_return;
        begin
            wait(mem_read_req == 1'b1); // Cho den khi I-Cache gui xuong RAM
            #20;                        // Gia lap thoi gian RAM tim du lieu (Tre 2 nhip)
            @(posedge clk);
            mem_data_in = block_data_to_return;
            mem_ready   = 1'b1;         // Bao du lieu da san sang
            @(posedge clk);
            mem_ready   = 1'b0;         // Tat tin hieu
        end
    endtask

    // 5. Kich ban kiem thu (Test Scenarios)
    initial begin
        // Khoi tao trang thai ban dau
        reset_n      = 0;
        cache_enable = 1;
        cpu_pc_addr  = 32'h00401A2C;
        mem_data_in  = 0;
        mem_ready    = 0;
        mem_ready   = 0;

        // Giu Reset trong 20ns roi mo ra de he thong chay
        #20;
        reset_n = 1;
        #10;

        // =========================================================
        // KICH BAN 1: COMPULSORY MISS (Lan dau doc - Cache con trong)
        // =========================================================
        $display("--- KICH BAN 1: Miss do Cache con trong ---");
        @(posedge clk);
        // CPU doi lenh o dia chi co duoi C (Offset 12)
        cpu_pc_addr = 32'h00401A2C; 
        
        // RAM tra ve 1 Thung 16 Bytes gom 4 lenh:
        // Lenh 1 (duoi 0): AAAAAAAA
        // Lenh 2 (duoi 4): BBBBBBBB
        // Lenh 3 (duoi 8): CCCCCCCC
        // Lenh 4 (duoi C): DDDDDDDD
        simulate_memory(128'hDDDDDDDD_CCCCCCCC_BBBBBBBB_AAAAAAAA);
        
        // Cho I-Cache xu ly xong va ha tin hieu STOP
        wait(cpu_stall == 0);
        $display("Time: %0t | CPU nhan lenh: %h", $time, cpu_inst_out);
        #10;

        // =========================================================
        // KICH BAN 2: CACHE HIT (Doc lenh lien ke)
        // =========================================================
        $display("--- KICH BAN 2: Cache Hit ---");
        @(posedge clk);
        // CPU tiep tuc doi lenh o vi tri duoi 4 (Offset 4) cung Thung do
        cpu_pc_addr = 32'h00401A24; 
        #1;
        wait(cpu_stall == 0);
        $display("Time: %0t | CPU nhan lenh: %h", $time, cpu_inst_out);
        #10;

        // =========================================================
        // KICH BAN 3: CONFLICT MISS (Tranh chap cung Index)
        // =========================================================
        $display("--- KICH BAN 3: Conflict Miss (Tranh gianh cho do) ---");
        @(posedge clk);
        // CPU doi lenh o Tag khac nhung cung Index A2
        cpu_pc_addr = 32'h12345A20; 
        
        // RAM se nap thung hang moi de len thung cu
        simulate_memory(128'h99999999_88888888_77777777_66666666);
        
        wait(cpu_stall == 0);
        $display("Time: %0t | CPU nhan lenh: %h", $time, cpu_inst_out);
        
        #50;
        $display("--- HOAN THANH KIEM THU ---");
        $finish;
    end

endmodule