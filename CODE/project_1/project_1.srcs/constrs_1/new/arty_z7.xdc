## =============================================================================
## File: arty_z7.xdc
## Rang buoc chan vat ly cho Kit Arty Z7
## =============================================================================

## Cong tac gat SW0 dieu khien Bat/Tat Cache (1: Bat Cache, 0: Tat Cache Bypass)
set_property -dict { PACKAGE_PIN M20   IOSTANDARD LVCMOS33 } [get_ports { cache_enable }];

