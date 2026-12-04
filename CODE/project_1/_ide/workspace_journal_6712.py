# 2026-11-10T11:15:01.467964700
import vitis

client = vitis.create_client()
client.set_workspace(path="project_1")

platform = client.get_component(name="platform_icache")
status = platform.build()

comp = client.get_component(name="app_uart")
comp.build()

