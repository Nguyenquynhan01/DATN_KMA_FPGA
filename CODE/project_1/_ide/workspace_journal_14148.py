# 2026-11-10T15:39:36.540523400
import vitis

client = vitis.create_client()
client.set_workspace(path="project_1")

platform = client.get_component(name="platform_icache")
status = platform.build()

comp = client.get_component(name="app_uart")
comp.build()

status = platform.build()

comp.build()

status = platform.build()

status = platform.build()

comp.build()

status = platform.build()

comp.build()

vitis.dispose()

