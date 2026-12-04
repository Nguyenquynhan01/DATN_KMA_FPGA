# 2026-11-10T10:32:04.883731
import vitis

client = vitis.create_client()
client.set_workspace(path="project_1")

platform = client.create_platform_component(name = "platform_icache",hw_design = "$COMPONENT_LOCATION/../Icache_datn.xsa",os = "standalone",cpu = "ps7_cortexa9_0",domain_name = "standalone_ps7_cortexa9_0",compiler = "gcc")

platform = client.get_component(name="platform_icache")
status = platform.build()

comp = client.create_app_component(name="app_uart",platform = "$COMPONENT_LOCATION/../platform_icache/export/platform_icache/platform_icache.xpfm",domain = "standalone_ps7_cortexa9_0")

status = platform.build()

comp = client.get_component(name="app_uart")
comp.build()

status = platform.build()

comp.build()

status = platform.build()

comp.build()

