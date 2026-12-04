# 2026-11-14T16:48:14.867743900
import vitis

client = vitis.create_client()
client.set_workspace(path="project_1")

platform = client.get_component(name="platform_icache")
status = platform.build()

comp = client.get_component(name="app_uart")
comp.build()

vitis.dispose()

vitis.dispose()

