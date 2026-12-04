`timescale 1ns / 1ps

// =============================================================================
// Module: main_memory
// Chuc nang: Mo phong bo nho chinh (DRAM/SRAM) voi do tre thuc te
// Ho tro:
//   1. Cong nap lenh theo Block 128-bit (16 Bytes / 4 lenh) cho I-Cache
//   2. Cong truy xuat du lieu 32-bit (Load/Store) cho CPU Data Memory
// =============================================================================

module main_memory (
    input  wire         clk,
    input  wire         reset_n,

    // Giao tiep voi Instruction Cache (Doc khoi 128-bit)
    input  wire         i_mem_req,     // Yeu cau doc tu I-Cache
    input  wire [31:0]  i_mem_addr,    // Dia chi Block (16-byte aligned)
    output reg  [127:0] i_mem_data,    // Khoi 128-bit tra ve cho I-Cache
    output reg          i_mem_ready,   // Bao da co du lieu

    // Giao tiep voi CPU Data Memory (Doc/Ghi 32-bit)
    input  wire         d_mem_req,     // Yeu cau truy cap tu CPU MEM stage
    input  wire         d_mem_we,      // 1: Write (SW), 0: Read (LW)
    input  wire [31:0]  d_mem_addr,    // Dia chi du lieu 32-bit
    input  wire [31:0]  d_mem_wdata,   // Du lieu can ghi
    output reg  [31:0]  d_mem_rdata,   // Du lieu doc duoc
    output reg          d_mem_ready    // Bao hoan tat thao tac du lieu
);

    // Kich thuoc bo nho: 1024 Words (4KB = 1024 x 32-bit words)
    reg [31:0] mem_array [0:1023];

    // Tham so cau hinh do tre truy xuat RAM (mac dinh 4 chu ky xung nhip)
    parameter RAM_LATENCY = 4;

    reg [3:0] i_latency_cnt;
    reg [3:0] d_latency_cnt;
    reg [31:0] latched_i_addr;
    reg [31:0] latched_d_addr;
    reg [31:0] latched_d_wdata;
    reg        latched_d_we;

    integer k;

    // Khoi tao bo nho mac dinh ve NOP khi nap
    initial begin
        for (k = 0; k < 1024; k = k + 1) begin
            mem_array[k] = 32'h00000013; // NOP (addi x0, x0, 0)
        end
    end

    // =========================================================================
    // 1. XU LY DOC LENH CHO INSTRUCTION CACHE (BLOCK 128-BIT)
    // =========================================================================
    reg [1:0] i_state;
    localparam I_IDLE = 2'd0;
    localparam I_WAIT = 2'd1;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            i_state       <= I_IDLE;
            i_latency_cnt <= 4'd0;
            i_mem_ready   <= 1'b0;
            i_mem_data    <= 128'd0;
            latched_i_addr<= 32'd0;
        end else begin
            case (i_state)
                I_IDLE: begin
                    i_mem_ready <= 1'b0;
                    if (i_mem_req) begin
                        latched_i_addr <= i_mem_addr;
                        i_latency_cnt  <= 4'd1;
                        i_state        <= I_WAIT;
                    end
                end

                I_WAIT: begin
                    if (i_latency_cnt < RAM_LATENCY) begin
                        i_latency_cnt <= i_latency_cnt + 1'b1;
                        i_mem_ready   <= 1'b0;
                    end else begin
                        // Da du do tre -> Ghep 4 words (128 bit) gui ve I-Cache
                        i_mem_data  <= {
                            mem_array[{latched_i_addr[11:4], 2'b11}],
                            mem_array[{latched_i_addr[11:4], 2'b10}],
                            mem_array[{latched_i_addr[11:4], 2'b01}],
                            mem_array[{latched_i_addr[11:4], 2'b00}]
                        };
                        i_mem_ready <= 1'b1;
                        i_state     <= I_IDLE;
                    end
                end
            endcase
        end
    end

    // =========================================================================
    // 2. XU LY TRUY CAP DU LIEU CHO CPU DATA MEMORY (WORD 32-BIT)
    // =========================================================================
    reg [1:0] d_state;
    localparam D_IDLE = 2'd0;
    localparam D_WAIT = 2'd1;

    wire [9:0] d_word_idx = latched_d_addr[11:2];

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            d_state        <= D_IDLE;
            d_latency_cnt  <= 4'd0;
            d_mem_ready    <= 1'b0;
            d_mem_rdata    <= 32'd0;
            latched_d_addr <= 32'd0;
            latched_d_wdata<= 32'd0;
            latched_d_we   <= 1'b0;
        end else begin
            case (d_state)
                D_IDLE: begin
                    d_mem_ready <= 1'b0;
                    if (d_mem_req) begin
                        latched_d_addr  <= d_mem_addr;
                        latched_d_wdata <= d_mem_wdata;
                        latched_d_we    <= d_mem_we;
                        d_latency_cnt   <= 4'd1;
                        d_state         <= D_WAIT;
                    end
                end

                D_WAIT: begin
                    if (d_latency_cnt < 1) begin
                        d_latency_cnt <= d_latency_cnt + 1'b1;
                        d_mem_ready   <= 1'b0;
                    end else begin
                        if (latched_d_we) begin
                            mem_array[d_word_idx] <= latched_d_wdata;
                        end else begin
                            d_mem_rdata <= mem_array[d_word_idx];
                        end
                        d_mem_ready <= 1'b1;
                        d_state     <= D_IDLE;
                    end
                end
            endcase
        end
    end

endmodule
