`timescale 1ns / 1ps

// =============================================================================
// Module: riscv_cpu
// Kien truc: RV32I 5-Stage Pipelined Processor
// Tang xu ly:
//   1. IF  (Instruction Fetch)   - Nap lenh & Quan ly PC
//   2. ID  (Instruction Decode)  - Giai ma & Doc 32 thanh ghi (x0-x31)
//   3. EX  (Execute)             - Tinh toan ALU & Re nhanh Branch/Jump
//   4. MEM (Memory Access)       - Doc / Ghi bo nho du lieu (LW / SW)
//   5. WB  (Write-Back)          - Ghi ket qua ve thanh ghi dich (rd)
// Tich hop:
//   - Forwarding Unit (Giai quyet xung dot du lieu RAW)
//   - Hazard Detection Unit (Xu ly Load-Use hazard & Branch flush)
//   - Ho tro tin hieu cpu_stall tu Instruction Cache
// =============================================================================

module riscv_cpu (
    input  wire         clk,
    input  wire         reset_n,

    // Giao tiep voi Instruction Cache (Tang IF)
    output wire [31:0]  cpu_pc_addr,      // Dia chi PC gui sang I-Cache
    input  wire [31:0]  cpu_inst_in,      // Lenh 32-bit nhan tu I-Cache
    input  wire         cpu_stall,        // Bao I-Cache dang ban (Miss)

    // Giao tiep voi Data Memory (Tang MEM)
    output reg          d_mem_req,        // Yeu cau truy cap bo nho du lieu
    output reg          d_mem_we,         // 1: Write (SW), 0: Read (LW)
    output reg  [31:0]  d_mem_addr,       // Dia chi du lieu
    output reg  [31:0]  d_mem_wdata,      // Du lieu can ghi
    input  wire [31:0]  d_mem_rdata,      // Du lieu doc ve
    input  wire         d_mem_ready,      // D-Mem da san sang

    // Tin hieu Giam sat / Debug
    output wire [31:0]  debug_pc,         // PC hien tai
    output wire [31:0]  debug_reg_x10,    // Gia tri thanh ghi a0 (x10) - chua ket qua ham
    output wire         debug_inst_retire // Bao 1 lenh da hoan tat xong tang WB
);

    // =========================================================================
    // KHAI BAO CAC TIN HIEU DIEU KHIEN & PIPELINE
    // =========================================================================

    // Tin hieu Re nhanh tu tang EX
    wire        branch_taken;
    wire [31:0] branch_target;

    // Tin hieu tu Hazard Detection Unit
    wire        load_use_hazard;
    wire        pipeline_flush;

    // =========================================================================
    // TANG 1: INSTRUCTION FETCH (IF)
    // =========================================================================
    reg [31:0] pc_reg;
    wire [31:0] pc_next;
    wire [31:0] pc_plus_4;

    assign pc_plus_4 = pc_reg + 32'd4;
    assign pc_next   = (branch_taken) ? branch_target : pc_plus_4;

    assign cpu_pc_addr = pc_reg;
    assign debug_pc    = pc_reg;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            pc_reg <= 32'h00000000;
        end else if (!cpu_stall && !load_use_hazard) begin
            pc_reg <= pc_next;
        end
    end

    // Thanh ghi chot tang IF/ID
    reg [31:0] if_id_pc;
    reg [31:0] if_id_inst;
    reg        if_id_valid;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            if_id_pc    <= 32'd0;
            if_id_inst  <= 32'h00000013; // NOP (addi x0, x0, 0)
            if_id_valid <= 1'b0;
        end else if (!cpu_stall) begin
            if (branch_taken || pipeline_flush) begin
                // Flush tang IF/ID khi nhay nhanh
                if_id_pc    <= 32'd0;
                if_id_inst  <= 32'h00000013;
                if_id_valid <= 1'b0;
            end else if (!load_use_hazard) begin
                if_id_pc    <= pc_reg;
                if_id_inst  <= cpu_inst_in;
                if_id_valid <= 1'b1;
            end
        end
    end

    // =========================================================================
    // TANG 2: INSTRUCTION DECODE (ID)
    // =========================================================================
    wire [6:0]  id_opcode = if_id_inst[6:0];
    wire [4:0]  id_rd     = if_id_inst[11:7];
    wire [2:0]  id_funct3 = if_id_inst[14:12];
    wire [4:0]  id_rs1    = if_id_inst[19:15];
    wire [4:0]  id_rs2    = if_id_inst[24:20];
    wire [6:0]  id_funct7 = if_id_inst[31:25];

    // 1. Tap thanh ghi Register File (32 thanh ghi x0 - x31)
    reg [31:0] reg_file [0:31];
    integer r;

    // Tin hieu Write-Back tu tang WB
    wire        wb_reg_write;
    wire [4:0]  wb_rd;
    wire [31:0] wb_data;

    wire [31:0] id_rdata1 = (id_rs1 == 5'd0) ? 32'd0 : 
                            (wb_reg_write && (wb_rd == id_rs1)) ? wb_data : reg_file[id_rs1];
    wire [31:0] id_rdata2 = (id_rs2 == 5'd0) ? 32'd0 : 
                            (wb_reg_write && (wb_rd == id_rs2)) ? wb_data : reg_file[id_rs2];

    assign debug_reg_x10 = reg_file[10]; // Thanh ghi a0 (x10)

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            for (r = 0; r < 32; r = r + 1) begin
                reg_file[r] <= 32'd0;
            end
        end else begin
            if (wb_reg_write && (wb_rd != 5'd0)) begin
                reg_file[wb_rd] <= wb_data;
            end
        end
    end

    // 2. Bo sinh hang so tuc thoi (Immediate Generator)
    reg [31:0] id_imm;
    always @(*) begin
        case (id_opcode)
            7'h13, 7'h03, 7'h67: // I-type (ADDI, LW, JALR)
                id_imm = {{20{if_id_inst[31]}}, if_id_inst[31:20]};
            7'h23: // S-type (SW)
                id_imm = {{20{if_id_inst[31]}}, if_id_inst[31:25], if_id_inst[11:7]};
            7'h63: // B-type (BEQ, BNE, BLT, BGE)
                id_imm = {{20{if_id_inst[31]}}, if_id_inst[31], if_id_inst[7], if_id_inst[30:25], if_id_inst[11:8], 1'b0};
            7'h37, 7'h17: // U-type (LUI, AUIPC)
                id_imm = {if_id_inst[31:12], 12'b0};
            7'h6f: // J-type (JAL)
                id_imm = {{12{if_id_inst[31]}}, if_id_inst[31], if_id_inst[19:12], if_id_inst[20], if_id_inst[30:21], 1'b0};
            default:
                id_imm = 32'd0;
        endcase
    end

    // 3. Khoi giai ma dieu khien (Control Unit)
    reg        id_reg_write;
    reg        id_mem_to_reg;
    reg        id_mem_read;
    reg        id_mem_write;
    reg        id_alu_src;
    reg [3:0]  id_alu_ctrl;
    reg        id_branch;
    reg        id_jump;
    reg        id_jalr;

    always @(*) begin
        // Mac dinh
        id_reg_write  = 1'b0;
        id_mem_to_reg = 1'b0;
        id_mem_read   = 1'b0;
        id_mem_write  = 1'b0;
        id_alu_src    = 1'b0;
        id_alu_ctrl   = 4'd0;
        id_branch     = 1'b0;
        id_jump       = 1'b0;
        id_jalr       = 1'b0;

        case (id_opcode)
            7'h33: begin // R-type (ADD, SUB, AND, OR, XOR, SLT)
                id_reg_write = 1'b1;
                id_alu_src   = 1'b0;
                case (id_funct3)
                    3'b000: id_alu_ctrl = (id_funct7[5]) ? 4'd1 : 4'd0; // SUB : ADD
                    3'b111: id_alu_ctrl = 4'd2; // AND
                    3'b110: id_alu_ctrl = 4'd3; // OR
                    3'b100: id_alu_ctrl = 4'd4; // XOR
                    3'b010: id_alu_ctrl = 4'd5; // SLT
                    3'b001: id_alu_ctrl = 4'd6; // SLL
                    3'b101: id_alu_ctrl = (id_funct7[5]) ? 4'd8 : 4'd7; // SRA : SRL
                    default: id_alu_ctrl = 4'd0;
                endcase
            end

            7'h13: begin // I-type ALU (ADDI, ANDI, ORI, XORI, SLTI)
                id_reg_write = 1'b1;
                id_alu_src   = 1'b1;
                case (id_funct3)
                    3'b000: id_alu_ctrl = 4'd0; // ADDI
                    3'b111: id_alu_ctrl = 4'd2; // ANDI
                    3'b110: id_alu_ctrl = 4'd3; // ORI
                    3'b100: id_alu_ctrl = 4'd4; // XORI
                    3'b010: id_alu_ctrl = 4'd5; // SLTI
                    3'b001: id_alu_ctrl = 4'd6; // SLLI
                    3'b101: id_alu_ctrl = (id_funct7[5]) ? 4'd8 : 4'd7; // SRAI : SRLI
                    default: id_alu_ctrl = 4'd0;
                endcase
            end

            7'h03: begin // I-type Load (LW)
                id_reg_write  = 1'b1;
                id_mem_to_reg = 1'b1;
                id_mem_read   = 1'b1;
                id_alu_src    = 1'b1;
                id_alu_ctrl   = 4'd0; // ADD tinh dia chi
            end

            7'h23: begin // S-type Store (SW)
                id_mem_write = 1'b1;
                id_alu_src   = 1'b1;
                id_alu_ctrl  = 4'd0; // ADD tinh dia chi
            end

            7'h63: begin // B-type Branch (BEQ, BNE, BLT, BGE)
                id_branch   = 1'b1;
                id_alu_ctrl = 4'd1; // SUB de so sanh
            end

            7'h6f: begin // J-type JAL
                id_reg_write = 1'b1;
                id_jump      = 1'b1;
            end

            7'h67: begin // I-type JALR
                id_reg_write = 1'b1;
                id_jalr      = 1'b1;
                id_alu_src   = 1'b1;
                id_alu_ctrl  = 4'd0;
            end

            7'h37: begin // U-type LUI
                id_reg_write = 1'b1;
                id_alu_src   = 1'b1;
                id_alu_ctrl  = 4'd9; // LUI pass imm
            end

            default: ;
        endcase
    end

    // Thanh ghi chot tang ID/EX
    reg [31:0] ex_pc;
    reg [31:0] ex_rdata1;
    reg [31:0] ex_rdata2;
    reg [31:0] ex_imm;
    reg [4:0]  ex_rs1;
    reg [4:0]  ex_rs2;
    reg [4:0]  ex_rd;
    reg [2:0]  ex_funct3;
    reg        ex_reg_write;
    reg        ex_mem_to_reg;
    reg        ex_mem_read;
    reg        ex_mem_write;
    reg        ex_alu_src;
    reg [3:0]  ex_alu_ctrl;
    reg        ex_branch;
    reg        ex_jump;
    reg        ex_jalr;
    reg        ex_valid;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            ex_pc         <= 32'd0;
            ex_rdata1     <= 32'd0;
            ex_rdata2     <= 32'd0;
            ex_imm        <= 32'd0;
            ex_rs1        <= 5'd0;
            ex_rs2        <= 5'd0;
            ex_rd         <= 5'd0;
            ex_funct3     <= 3'd0;
            ex_reg_write  <= 1'b0;
            ex_mem_to_reg <= 1'b0;
            ex_mem_read   <= 1'b0;
            ex_mem_write  <= 1'b0;
            ex_alu_src    <= 1'b0;
            ex_alu_ctrl   <= 4'd0;
            ex_branch     <= 1'b0;
            ex_jump       <= 1'b0;
            ex_jalr       <= 1'b0;
            ex_valid      <= 1'b0;
        end else if (!cpu_stall) begin
            if (branch_taken || load_use_hazard || !if_id_valid) begin
                // Chen bong bong (Bubble / NOP) khi Stall hoac Re nhanh
                ex_reg_write  <= 1'b0;
                ex_mem_to_reg <= 1'b0;
                ex_mem_read   <= 1'b0;
                ex_mem_write  <= 1'b0;
                ex_branch     <= 1'b0;
                ex_jump       <= 1'b0;
                ex_jalr       <= 1'b0;
                ex_valid      <= 1'b0;
            end else begin
                ex_pc         <= if_id_pc;
                ex_rdata1     <= id_rdata1;
                ex_rdata2     <= id_rdata2;
                ex_imm        <= id_imm;
                ex_rs1        <= id_rs1;
                ex_rs2        <= id_rs2;
                ex_rd         <= id_rd;
                ex_funct3     <= id_funct3;
                ex_reg_write  <= id_reg_write;
                ex_mem_to_reg <= id_mem_to_reg;
                ex_mem_read   <= id_mem_read;
                ex_mem_write  <= id_mem_write;
                ex_alu_src    <= id_alu_src;
                ex_alu_ctrl   <= id_alu_ctrl;
                ex_branch     <= id_branch;
                ex_jump       <= id_jump;
                ex_jalr       <= id_jalr;
                ex_valid      <= 1'b1;
            end
        end
    end

    // =========================================================================
    // TANG 3: EXECUTE (EX) & FORWARDING UNIT
    // =========================================================================
    reg [31:0] mem_alu_result;
    reg [4:0]  mem_rd;
    reg        mem_reg_write;

    // 1. Khoi Forwarding Unit (Bat cau du lieu)
    reg [1:0] forward_a;
    reg [1:0] forward_b;

    always @(*) begin
        // Forward A
        if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == ex_rs1))
            forward_a = 2'b10; // Forward tu EX/MEM
        else if (wb_reg_write && (wb_rd != 5'd0) && (wb_rd == ex_rs1))
            forward_a = 2'b01; // Forward tu MEM/WB
        else
            forward_a = 2'b00; // Khong forward

        // Forward B
        if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == ex_rs2))
            forward_b = 2'b10;
        else if (wb_reg_write && (wb_rd != 5'd0) && (wb_rd == ex_rs2))
            forward_b = 2'b01;
        else
            forward_b = 2'b00;
    end

    // Chon toan hang ALU sau Forwarding
    wire [31:0] alu_op1 = (forward_a == 2'b10) ? mem_alu_result :
                          (forward_a == 2'b01) ? wb_data : ex_rdata1;

    wire [31:0] alu_fwd_op2 = (forward_b == 2'b10) ? mem_alu_result :
                              (forward_b == 2'b01) ? wb_data : ex_rdata2;

    wire [31:0] alu_op2 = (ex_alu_src) ? ex_imm : alu_fwd_op2;

    // 2. Bo tinh toan ALU
    reg [31:0] alu_out;
    always @(*) begin
        case (ex_alu_ctrl)
            4'd0: alu_out = alu_op1 + alu_op2;                    // ADD
            4'd1: alu_out = alu_op1 - alu_op2;                    // SUB
            4'd2: alu_out = alu_op1 & alu_op2;                    // AND
            4'd3: alu_out = alu_op1 | alu_op2;                    // OR
            4'd4: alu_out = alu_op1 ^ alu_op2;                    // XOR
            4'd5: alu_out = ($signed(alu_op1) < $signed(alu_op2)) ? 32'd1 : 32'd0; // SLT
            4'd6: alu_out = alu_op1 << alu_op2[4:0];              // SLL
            4'd7: alu_out = alu_op1 >> alu_op2[4:0];              // SRL
            4'd8: alu_out = $signed(alu_op1) >>> alu_op2[4:0];    // SRA
            4'd9: alu_out = ex_imm;                               // LUI
            default: alu_out = 32'd0;
        endcase
    end

    // 3. Xu ly Re nhanh & Nhay (Branch / Jump Target)
    reg branch_cond;
    always @(*) begin
        case (ex_funct3)
            3'b000: branch_cond = (alu_op1 == alu_fwd_op2);                         // BEQ
            3'b001: branch_cond = (alu_op1 != alu_fwd_op2);                         // BNE
            3'b100: branch_cond = ($signed(alu_op1) < $signed(alu_fwd_op2));       // BLT
            3'b101: branch_cond = ($signed(alu_op1) >= $signed(alu_fwd_op2));      // BGE
            3'b110: branch_cond = (alu_op1 < alu_fwd_op2);                         // BLTU
            3'b111: branch_cond = (alu_op1 >= alu_fwd_op2);                        // BGEU
            default: branch_cond = 1'b0;
        endcase
    end

    assign branch_taken  = ex_valid && ((ex_branch && branch_cond) || ex_jump || ex_jalr);
    assign branch_target = (ex_jalr) ? (alu_op1 + ex_imm) : (ex_pc + ex_imm);

    // Hazard detection cho Load-Use
    assign load_use_hazard = ex_mem_read && ((ex_rd == id_rs1) || (ex_rd == id_rs2)) && (ex_rd != 5'd0);
    assign pipeline_flush  = branch_taken;

    // Thanh ghi chot tang EX/MEM
    reg [31:0] mem_pc_plus_4;
    reg [31:0] mem_wdata;
    reg        mem_mem_to_reg;
    reg        mem_mem_read;
    reg        mem_mem_write;
    reg        mem_jump;
    reg        mem_valid;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            mem_pc_plus_4  <= 32'd0;
            mem_alu_result <= 32'd0;
            mem_wdata      <= 32'd0;
            mem_rd         <= 5'd0;
            mem_reg_write  <= 1'b0;
            mem_mem_to_reg <= 1'b0;
            mem_mem_read   <= 1'b0;
            mem_mem_write  <= 1'b0;
            mem_jump       <= 1'b0;
            mem_valid      <= 1'b0;
        end else if (!cpu_stall) begin
            mem_pc_plus_4  <= ex_pc + 32'd4;
            mem_alu_result <= alu_out;
            mem_wdata      <= alu_fwd_op2;
            mem_rd         <= ex_rd;
            mem_reg_write  <= ex_reg_write;
            mem_mem_to_reg <= ex_mem_to_reg;
            mem_mem_read   <= ex_mem_read;
            mem_mem_write  <= ex_mem_write;
            mem_jump       <= (ex_jump || ex_jalr);
            mem_valid      <= ex_valid;
        end
    end

    // =========================================================================
    // TANG 4: MEMORY ACCESS (MEM)
    // =========================================================================
    always @(*) begin
        d_mem_req   = mem_valid && (mem_mem_read || mem_mem_write);
        d_mem_we    = mem_mem_write;
        d_mem_addr  = mem_alu_result;
        d_mem_wdata = mem_wdata;
    end

    // Thanh ghi chot tang MEM/WB
    reg [31:0] wb_rdata;
    reg [31:0] wb_alu_result;
    reg [31:0] wb_pc_plus_4;
    reg        wb_mem_to_reg;
    reg        wb_jump;
    reg        wb_valid;
    reg [4:0]  wb_rd_reg;
    reg        wb_reg_write_reg;

    assign wb_rd        = wb_rd_reg;
    assign wb_reg_write = wb_reg_write_reg;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            wb_rdata         <= 32'd0;
            wb_alu_result    <= 32'd0;
            wb_pc_plus_4     <= 32'd0;
            wb_rd_reg        <= 5'd0;
            wb_reg_write_reg <= 1'b0;
            wb_mem_to_reg    <= 1'b0;
            wb_jump          <= 1'b0;
            wb_valid         <= 1'b0;
        end else if (!cpu_stall) begin
            wb_rdata         <= d_mem_rdata;
            wb_alu_result    <= mem_alu_result;
            wb_pc_plus_4     <= mem_pc_plus_4;
            wb_rd_reg        <= mem_rd;
            wb_reg_write_reg <= mem_reg_write;
            wb_mem_to_reg    <= mem_mem_to_reg;
            wb_jump          <= mem_jump;
            wb_valid         <= mem_valid;
        end
    end

    // =========================================================================
    // TANG 5: WRITE-BACK (WB)
    // =========================================================================
    assign wb_data = (wb_jump)       ? wb_pc_plus_4 :
                     (wb_mem_to_reg) ? wb_rdata : wb_alu_result;

    assign debug_inst_retire = wb_valid && !cpu_stall;

endmodule
