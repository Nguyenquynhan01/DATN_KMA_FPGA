# THIẾT KẾ VÀ HIỆN THỰC HÓA BỘ NHỚ CACHE LỆNH (INSTRUCTION CACHE) CHO BỘ XỬ LÝ RISC-V 32-BIT TRÊN FPGA ZYNQ-7000

> **Đề tài Đồ án Tốt nghiệp:** Nghiên cứu và thiết kế bộ nhớ Cache lệnh cho bộ xử lý RISC-V trên FPGA  
> **Sinh viên thực hiện:** Nguyễn Thị Quỳnh An — Lớp DT6B — Học viện Kỹ thuật Mật mã (KMA)  
> **Giảng viên hướng dẫn:** ThS. Dương Tuấn Đạt — Khoa Điện tử Vi mạch  
> **Nền tảng phần cứng:** Kit phát triển **Digilent Arty Z7-20** (Chip SoC Xilinx Zynq-7000 `xc7z020clg400-2`)  
> **Công cụ thiết kế & kiểm thử:** Xilinx Vivado 2026.1 & Vitis Unified IDE 2026.1  

---

## 1. Giới thiệu tổng quan

Dự án hiện thực hóa hệ thống SoC **RISC-V 32-bit (RV32I) 5 tầng Pipeline** tích hợp bộ nhớ đệm lệnh **Instruction Cache (I-Cache) 4 KB Direct-Mapped** đạt hiệu năng **0 chu kỳ chờ (0 wait-state)** khi Hit, kết hợp giao tiếp chuẩn công nghiệp **AXI4 Full 64-bit** và hệ thống đo đạc thực nghiệm **Hardware/Software Co-design** (FPGA PL + ARM Cortex-A9 PS) trên bo mạch Digilent Arty Z7-20.

### Các đặc điểm kỹ thuật chính:
* **Lõi CPU (`riscv_cpu.v`):** Kiến trúc RV32I 5 tầng đường ống (`IF - ID - EX - MEM - WB`), tích hợp đầy đủ **Forwarding Unit** (chống xung đột dữ liệu RAW), **Hazard Detection Unit** (chống Load-Use Hazard), **Branch Flush** và tín hiệu đóng băng đường ống `cpu_stall`.
* **I-Cache 4 KB (`instruction_cache.v`):** Tổ chức **256 dòng × 16 Bytes** (4 lệnh RISC-V/dòng), phân rã địa chỉ `Tag (20-bit) | Index (8-bit) | Offset (4-bit)`, bộ chọn `MUX 4:1`, FSM 2 trạng thái (`STATE_COMPARE`, `STATE_ALLOCATE`), hỗ trợ **công tắc vật lý `SW0` (chân M20)** để bật/tắt Cache (Bypass Mode) theo thời gian thực.
* **Cầu nối AXI4 & Boot ROM (`axi_master_bridge.v`):** Chuyển đổi yêu cầu nạp khối 128-bit từ Cache thành giao dịch **AXI4 Read Burst 2-beat 64-bit** ra cổng `S_AXI_HP0` của Zynq PS, kèm Boot ROM nạp sẵn chương trình kiểm thử tính tổng $S = \sum_{i=1}^{10} i = 55$.
* **Giám sát hiệu năng & Vitis Co-design (`riscv_soc_top.v`, `app_uart/src/main.c`):** Tích hợp chốt khóa `benchmark_done`, đọc 4 thanh ghi (`x10`, `cycle_count`, `cache_hit_count`, `cache_miss_count`) qua 2 khối IP **AXI GPIO** (`0x41200000`, `0x41210000`), reset mềm PL qua thanh ghi Zynq SLCR (`0xF8000240`) và truyền báo cáo lên máy tính qua **UART 115200 baud**.

---

## 2. Cây thư mục dự án (Directory Tree)

```text
DATN_KMA_FPGA/
├── README.md                                        # Tài liệu hướng dẫn và mô tả cấu trúc dự án
├── .gitignore                                       # Loại trừ file tạm, log và cache của Vivado/Vitis
└── CODE/
    └── project_1/                                   # Project chính Vivado 2026.1 & Vitis Unified IDE 2026.1
        ├── project_1.xpr                            # File dự án gốc Vivado (mở bằng Vivado GUI)
        ├── Icache_datn.xsa                          # File mô tả phần cứng (Hardware Platform) xuất cho Vitis
        │
        ├── project_1.srcs/                          # Thư mục mã nguồn thiết kế, kiểm thử & ràng buộc chân
        │   ├── sources_1/
        │   │   ├── new/                             # Mã nguồn RTL Verilog HDL chính của hệ thống
        │   │   │   ├── riscv_soc_top.v              # Top-level SoC: nối CPU, I-Cache, AXI Bridge, d_ram, Counters
        │   │   │   ├── riscv_cpu.v                  # Lõi CPU RISC-V RV32I 5 tầng Pipeline
        │   │   │   ├── instruction_cache.v          # Bộ nhớ đệm lệnh I-Cache 4KB (Direct-Mapped + Bypass)
        │   │   │   └── axi_master_bridge.v          # Cầu nối AXI4 Master 64-bit & Boot ROM kiểm thử
        │   │   └── bd/design_1/                     # Vivado Block Design tích hợp Zynq PS7, AXI SmartConnect, AXI GPIO
        │   │
        │   ├── sim_1/new/                           # Bộ Testbench mô phỏng chức năng (Vivado XSim)
        │   │   ├── tb_instruction_cache.v           # Unit Test I-Cache (Cold Miss, Hit, Conflict Miss)
        │   │   ├── tb_riscv_soc.v                   # Testbench SoC đối đầu: Bật Cache vs Tắt Cache (Bypass)
        │   │   └── axi_slave_mem.v                  # Mô hình bộ nhớ AXI4 Slave mô phỏng độ trễ RAM ngoài (READ_LATENCY=4)
        │   │
        │   └── constrs_1/new/                       # File ràng buộc vật lý (Constraints) cho kit Digilent Arty Z7-20
        │       ├── arty_z7.xdc                      # Ràng buộc chân SW0 (chân M20, Bank 35) và chuẩn I/O LVCMOS33
        │       └── PIN.xdc                          # File khai báo chân bổ sung
        │
        ├── project_1.runs/                          # Kết quả Synthesis, Implementation & Bitstream
        │   ├── impl_1/
        │   │   ├── design_1_wrapper.bit             # Bitstream hoàn chỉnh nạp trực tiếp xuống FPGA
        │   │   ├── design_1_wrapper_utilization_placed.rpt     # Báo cáo tài nguyên FPGA chốt sau Place & Route
        │   │   ├── design_1_wrapper_timing_summary_routed.rpt  # Báo cáo định thời (Timing: 50MHz, WNS = +8.445ns)
        │   │   └── design_1_wrapper_power_routed.rpt           # Báo cáo công suất tiêu thụ (1.676W tổng chip)
        │   └── design_1_riscv_soc_top_0_0_synth_1/
        │       └── design_1_riscv_soc_top_0_0_utilization_synth.rpt # Tài nguyên riêng lõi RISC-V + I-Cache
        │
        ├── app_uart/                                # Project phần mềm nhúng C trên Vitis Unified IDE (ARM Cortex-A9)
        │   └── src/
        │       ├── main.c                           # Chương trình điều khiển reset SLCR, đọc AXI GPIO & in kết quả UART
        │       ├── CMakeLists.txt                   # Cấu hình build Vitis 2026.1
        │       └── lscript.ld                       # Linker script bộ nhớ cho ARM Cortex-A9
        │
        └── platform_icache/                         # Vitis Hardware Platform & BSP (tạo từ Icache_datn.xsa)
```

---

## 3. Kết quả thực nghiệm & Tài nguyên phần cứng đã kiểm chứng

### 3.1. Kết quả đo đạc hiệu năng (Chương trình tính tổng $S = \sum_{i=1}^{10} i = 55$, `32` câu lệnh hoàn thành)

| Môi trường kiểm chứng | Chế độ Bật I-Cache (`SW0 = ON`) | Chế độ Tắt I-Cache (`SW0 = OFF`) | Hệ số tăng tốc (Speedup) | Chu kỳ tiết kiệm |
| :--- | :--- | :--- | :---: | :---: |
| **Mô phỏng Vivado XSim** (`tb_riscv_soc.v`) | **75 chu kỳ** (`54` Hit, `3` Miss, Hit Rate **94,74%**) | **378 chu kỳ** (`0` Hit, `54` Miss, Hit Rate `0,00%`) | **5,04 lần** | **303 chu kỳ** (`-80,16%`) |
| **Phần cứng Kit Arty Z7** (`Vitis / UART`) | **76 chu kỳ** (`55` Hit, `3` Miss, Hit Rate **94,83%**) | **379 chu kỳ** (`0` Hit, `55` Miss, Hit Rate `0,00%`) | **4,99 lần** | **303 chu kỳ** (`-79,95%`) |

> **Phép toán kiểm chứng:** Mỗi lần nạp khối qua `axi_master_bridge.v` tốn đúng **7 chu kỳ** (`1` chu kỳ chuyển FSM + `5` chu kỳ `wait_cnt = 0..4` + `1` chu kỳ `mem_ready`). Trên XSim: `54 + 3 × 7 = 75` chu kỳ (so với `54 × 7 = 378` chu kỳ). Trên phần cứng thật Vitis, thanh ghi chốt `benchmark_done <= 1'b1` trễ hơn đúng `+1` chu kỳ so với `wait()` của testbench nên ghi nhận `76` và `379` chu kỳ.

### 3.2. Kết quả tổng hợp & Định tuyến FPGA (`xc7z020clg400-2`)

| Tài nguyên / Chỉ tiêu | Riêng lõi `riscv_soc_top_0` (OOC Synth) | Toàn hệ thống Synthesis (`design_1`) | Toàn hệ thống chốt Place & Route | Tỷ lệ sử dụng |
| :--- | :---: | :---: | :---: | :---: |
| **Slice LUTs (Tổng)** | `1.634` *(1.394 Logic + 240 RAM)* | `2.741` *(2.490 Logic + 251 Mem)* | **`2.401 / 53.200`** *(2.150 Logic + 251 Mem)* | **4,51%** |
| **LUT as Distributed RAM** | `240` *(`60 RAM256X1S × 4`)* | `250` *(`+10` ở `auto_pc_0`)* | **`250`** *(+ `1` SRL16E = `251` Mem)* | **1,44%** |
| **Slice Registers (FFs)** | **`1.090`** *(1,02%)* | `3.072` | **`2.807 / 106.400`** | **2,64%** |
| **Slices (`SLICEL + SLICEM`)** | — | — | **`1.016 / 13.300`** *(666 + 350)* | **7,64%** |
| **F7 Muxes / F8 Muxes** | `128 / 64` | `130 / 64` | **`129 / 64`** | **0,48%** |
| **Block RAM / DSP48E1** | `0 / 0` | `0 / 0` | **`0 / 0`** | **0,00%** |
| **Chân I/O vật lý (IOB)** | `0` *(nối nội bộ)* | `1` | **`1 / 125`** *(Công tắc `SW0` - M20)* | **0,80%** |
| **Định thời (Timing @ 50 MHz)** | — | — | **$\text{WNS} = +8{,}445\text{ ns}$** ($F_{\max} \approx \mathbf{86{,}54\text{ MHz}}$) | Đạt (`0` lỗi) |
| **Công suất (Power)** | — | — | **`1,676 W`** tổng chip *(PL động ~`0,011 W`)* | — |

---

## 4. Hướng dẫn cài đặt, mô phỏng và chạy thực nghiệm

### 4.1. Chạy mô phỏng chức năng trên Vivado Simulator (XSim)
1. Mở **Vivado 2026.1**, chọn **Open Project** và trỏ tới file `CODE/project_1/project_1.xpr`.
2. Trong khung **Sources → Simulation Sources (`sim_1`)**:
   * Để kiểm thử đơn vị bộ nhớ đệm: Chuột phải vào `tb_instruction_cache.v` → **Set as Top**, sau đó chọn **Flow Navigator → Simulation → Run Simulation → Run Behavioral Simulation** (kết thúc ở ~160 ns, kiểm tra đủ 3 kịch bản *Cold Miss*, *Cache Hit 0 wait-state*, *Conflict Miss*).
   * Để kiểm thử đối đầu toàn SoC: Chuột phải vào `tb_riscv_soc.v` → **Set as Top**, chạy **Run Behavioral Simulation** và bấm **Run All** (`F3`) để xem kết quả so sánh trong **Tcl Console** (`75` vs `378` chu kỳ, Speedup `5,04x`).

### 4.2. Xem báo cáo tài nguyên & định thời trong Vivado
* Trong **Flow Navigator → IMPLEMENTATION**:
  * Mở **Open Implemented Design → Report Utilization** (hoặc mở trực tiếp file `CODE/project_1/project_1.runs/impl_1/design_1_wrapper_utilization_placed.rpt`).
  * Chọn **Report Timing Summary** / **Report Power** để kiểm tra chi tiết `WNS = +8,445 ns` và công suất `1,676 W`.

### 4.3. Nạp Bitstream và chạy Demo phần cứng trên Digilent Arty Z7-20
1. Kết nối cáp Micro-USB từ cổng **PROG/UART** trên kit **Digilent Arty Z7** vào máy tính (đặt jumper nguồn sang USB).
2. Mở **Vitis Unified IDE 2026.1**, chọn workspace là thư mục `CODE/project_1/`.
3. Mở **Vitis Serial Monitor** (hoặc PuTTY / Tera Term) kết nối tới cổng COM của Arty Z7 với cấu hình:
   * **Baudrate:** `115200` | **Data:** `8 bit` | **Parity:** `None` | **Stop:** `1 bit`.
4. Build và Run ứng dụng `app_uart` lên board (file bitstream `Icache_datn.bit` và phần cứng `Icache_datn.xsa` sẽ được nạp tự động).
5. **Thử nghiệm trực tiếp bằng công tắc `SW0`:**
   * Gạt **`SW0 = ON` (mức 1):** Terminal in ra `a0 (x10) = 55 | Cycles = 76 | Hits = 55 | Misses = 3 | Hit Rate: 94.83 %`.
   * Gạt **`SW0 = OFF` (mức 0):** Sau chu kỳ reset tự động qua Zynq SLCR (mỗi 3 giây), Terminal in ra `a0 (x10) = 55 | Cycles = 379 | Hits = 0 | Misses = 55 | Hit Rate: 0.00 %`.
