
## Dùng để Bật/Tắt Cache (Gạt lên 1: Bật I-Cache, Gạt xuống 0: Tắt Cache Bypass)
set_property -dict { PACKAGE_PIN M20    IOSTANDARD LVCMOS33 } [get_ports { cache_enable }];
