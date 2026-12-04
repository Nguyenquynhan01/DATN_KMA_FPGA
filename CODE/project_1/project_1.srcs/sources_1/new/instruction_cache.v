`timescale 1ns / 1ps

// =============================================================================
// Module: instruction_cache
// Kiến trúc: Direct-Mapped Cache 4KB (256 dòng x 16 Bytes)
// Hỗ trợ tính năng:
//   - cache_enable = 1: Bật Cache (Hoạt động bình thường - Tăng tốc)
//   - cache_enable = 0: Tắt Cache (Chế độ Bypass - Mỗi lệnh đều phải đọc RAM)
// =============================================================================

module instruction_cache (
    input  wire         clk,
    input  wire         reset_n,           // Active-low reset
    input  wire         cache_enable,      // 1: Bật Cache, 0: Tắt Cache (Bypass)

    // Giao tiếp với CPU (Instruction Fetch Stage)
    input  wire [31:0]  cpu_pc_addr,       // Địa chỉ PC từ CPU
    output reg  [31:0]  cpu_inst_out,      // Lệnh 32-bit trả về cho CPU
    output reg          cpu_stall,         // Tín hiệu bắt CPU dừng lại (Stall) khi Miss

    // Giao tiếp với Memory / AXI Bridge 
    output reg          mem_read_req,      // Yêu cầu đọc dữ liệu
    output reg  [31:0]  mem_addr,          // Địa chỉ khối cần đọc
    input  wire [127:0] mem_data_in,       // Khối dữ liệu 16-byte (128-bit) trả về
    input  wire         mem_ready          // Báo hoàn tất nạp dữ liệu
);

    // 1. THÔNG SỐ CẤU HÌNH (PARAMETERS)
    parameter TAG_WIDTH    = 20;
    parameter INDEX_WIDTH  = 8;
    parameter OFFSET_WIDTH = 4;
    parameter CACHE_LINES  = 256;         // 256 dòng x 16B = 4KB

    parameter STATE_COMPARE  = 1'b0;
    parameter STATE_ALLOCATE = 1'b1;

    // 2. KHAI BÁO BỘ NHỚ TRONG CACHE (TAG, DATA, VALID)
    reg [TAG_WIDTH-1:0] tag_memory  [0:CACHE_LINES-1];
    reg [127:0]         data_memory [0:CACHE_LINES-1];
    reg                 valid_bits  [0:CACHE_LINES-1];

    integer i;

    // 3. TÁCH ĐỊA CHỈ PC
    wire [TAG_WIDTH-1:0]    current_tag;
    wire [INDEX_WIDTH-1:0]  current_index;
    wire [OFFSET_WIDTH-1:0] current_offset;

    assign current_tag    = cpu_pc_addr[31:12];
    assign current_index  = cpu_pc_addr[11:4];
    assign current_offset = cpu_pc_addr[3:0];

    // 4. KIỂM TRA HIT/MISS (Nếu cache_enable = 0, luôn luôn coi là Miss)
    wire cache_hit;
    assign cache_hit = cache_enable && 
                       (valid_bits[current_index] == 1'b1) && 
                       (tag_memory[current_index] == current_tag);

    // 5. MÁY TRẠNG THÁI (FSM)
    reg state, next_state;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= STATE_COMPARE;
            for (i = 0; i < CACHE_LINES; i = i + 1) begin
                valid_bits[i] <= 1'b0;
            end
        end else begin
            state <= next_state;
            if (state == STATE_ALLOCATE && mem_ready == 1'b1) begin
                if (cache_enable) begin
                    valid_bits[current_index] <= 1'b1;
                end else begin
                    valid_bits[current_index] <= 1'b0; // Không lưu vào Cache khi Bypass
                end
            end
        end
    end

    // 6. ĐIỀU KHIỂN CHUYỂN TRẠNG THÁI & TÍN HIỆU RA
    always @(*) begin
        next_state   = state;
        cpu_stall    = 1'b0;
        mem_read_req = 1'b0;
        mem_addr     = {current_tag, current_index, 4'b0000};

        case (state)
            STATE_COMPARE: begin
                if (cache_hit) begin
                    cpu_stall    = 1'b0;           
                    mem_read_req = 1'b0;
                    next_state   = STATE_COMPARE;
                end else begin
                    // CACHE MISS (hoặc đang tắt Cache)
                    cpu_stall    = 1'b1;         // Dừng CPU chờ nạp
                    mem_read_req = 1'b1;         // Yêu cầu nạp từ bộ nhớ ngoài
                    mem_addr     = {current_tag, current_index, 4'b0000}; 
                    next_state   = STATE_ALLOCATE;
                end
            end

            STATE_ALLOCATE: begin
                mem_addr = {current_tag, current_index, 4'b0000};
                
                if (mem_ready) begin
                    mem_read_req = 1'b0;
                    if (cache_enable) begin
                        cpu_stall  = 1'b1;
                        next_state = STATE_COMPARE; // Quay lại Compare để đọc từ Cache
                    end else begin
                        // Chế độ Bypass: Bỏ stall 1 chu kỳ để CPU lấy lệnh trực tiếp
                        cpu_stall  = 1'b0;
                        next_state = STATE_COMPARE;
                    end
                end else begin
                    cpu_stall    = 1'b1;
                    mem_read_req = 1'b1;
                    next_state   = STATE_ALLOCATE;
                end
            end
            
            default: next_state = STATE_COMPARE;
        endcase
    end

    // 7. CẬP NHẬT DỮ LIỆU TỪ RAM VÀO CACHE (Chỉ khi cache_enable = 1)
    always @(posedge clk) begin
        if (state == STATE_ALLOCATE && mem_ready == 1'b1 && cache_enable) begin
            data_memory[current_index] <= mem_data_in;
            tag_memory[current_index]  <= current_tag;
        end
    end

    // 8. TRÍCH XUẤT LỆNH 32-BIT GỬI VỀ CPU
    wire [127:0] current_block = data_memory[current_index];

    reg [31:0] bypass_word;
    always @(*) begin
        case (current_offset[3:2])
            2'b00: bypass_word = mem_data_in[31:0];
            2'b01: bypass_word = mem_data_in[63:32];
            2'b10: bypass_word = mem_data_in[95:64];
            2'b11: bypass_word = mem_data_in[127:96];
        endcase
    end

    always @(*) begin
        if (state == STATE_COMPARE && cache_hit) begin
            // Đọc lệnh từ mảng Cache khi Hit
            case (current_offset[3:2])
                2'b00: cpu_inst_out = current_block[31:0];
                2'b01: cpu_inst_out = current_block[63:32];
                2'b10: cpu_inst_out = current_block[95:64];
                2'b11: cpu_inst_out = current_block[127:96];
            endcase
        end else if (state == STATE_ALLOCATE && mem_ready && !cache_enable) begin
            // Chế độ Bypass: Lấy lệnh trực tiếp từ ngõ ra của Memory
            cpu_inst_out = bypass_word;
        end else begin
            cpu_inst_out = 32'b0;
        end
    end

endmodule
