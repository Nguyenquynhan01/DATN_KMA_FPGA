#include <stdio.h>
#include "xil_printf.h"
#include "xil_io.h"
#include "xparameters.h"
#include "sleep.h"

// Địa chỉ cơ sở của 2 khối AXI GPIO trên Zynq bus (Từ xparameters.h)
#ifndef XPAR_AXI_GPIO_0_BASEADDR
#define XPAR_AXI_GPIO_0_BASEADDR 0x41200000
#endif

#ifndef XPAR_AXI_GPIO_1_BASEADDR
#define XPAR_AXI_GPIO_1_BASEADDR 0x41210000
#endif

// Thanh ghi điều khiển SLCR của Zynq-7000 để Reset phần cứng FPGA (PL)
#define SLCR_UNLOCK_REG     0xF8000008
#define SLCR_LOCK_REG       0xF8000004
#define SLCR_FPGA_RST_REG   0xF8000240

// Hàm reset nóng lại toàn bộ CPU RISC-V và bộ nhớ Cache trong FPGA
void reset_riscv_hardware(void)
{
    Xil_Out32(SLCR_UNLOCK_REG, 0xDF0D);  // Mở khóa SLCR
    Xil_Out32(SLCR_FPGA_RST_REG, 0x01);  // Kéo FCLK_RESET0_N về 0 (Kích hoạt Reset CPU)
    usleep(1000);                        // Giữ trạng thái Reset 1 mili-giây
    Xil_Out32(SLCR_FPGA_RST_REG, 0x00);  // Thả FCLK_RESET0_N lên 1 (Khởi động lại CPU)
    Xil_Out32(SLCR_LOCK_REG, 0x767B);    // Khóa lại SLCR
    usleep(10000);                       // Chờ 10ms để CPU RISC-V chạy xong bài toán
}

int main()
{
    xil_printf("\r\n=======================================================\r\n");
    xil_printf("  KHOI DONG HE THONG DO DONG HIEU NANG I-CACHE RISC-V  \r\n");
    xil_printf("=======================================================\r\n");

    while (1) {
        // Tự động Reset nóng CPU RISC-V để cập nhật ngay trạng thái công tắc SW0
        reset_riscv_hardware();

        // Đọc trực tiếp các thanh ghi từ FPGA PL qua bus AXI-Lite
        u32 result_x10 = Xil_In32(XPAR_AXI_GPIO_0_BASEADDR + 0x00);
        u32 cycles     = Xil_In32(XPAR_AXI_GPIO_0_BASEADDR + 0x08);
        u32 hits       = Xil_In32(XPAR_AXI_GPIO_1_BASEADDR + 0x00);
        u32 misses     = Xil_In32(XPAR_AXI_GPIO_1_BASEADDR + 0x08);

        float hit_rate = 0.0f;
        if ((hits + misses) > 0) {
            hit_rate = (hits * 100.0f) / (hits + misses);
        }

        // IN DÒNG DEBUG ĐỂ KIỂM TRA CHÍNH XÁC GIÁ TRỊ TỪNG THANH GHI
        xil_printf("\r\n[DEBUG DOC GIA TRI PHAN CUNG]:\r\n");
        xil_printf("  -> a0 (x10) = %d | Cycles = %d | Hits = %d | Misses = %d\r\n", result_x10, cycles, hits, misses);

        if (hits > 0) {
            xil_printf("  => CHE DO: >>> DANG BAT I-CACHE (SW0 = ON) <<<\r\n");
        } else {
            xil_printf("  => CHE DO: >>> DANG TAT CACHE - BYPASS RAM (SW0 = OFF) <<<\r\n");
        }
        printf(    "  => Ty le trung Cache (Hit Rate): %.2f %%\r\n", hit_rate);
        xil_printf("-------------------------------------------------------\r\n");

        sleep(3);
    }

    return 0;
}
