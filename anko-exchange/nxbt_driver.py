import sys

import nxbt

nx = nxbt.Nxbt()
idx = nx.create_controller(nxbt.PRO_CONTROLLER)
print("WAITING_FOR_CONNECTION", flush=True)
nx.wait_for_connection(idx)
print("CONNECTED", flush=True)
for line in sys.stdin:
    name = line.strip().upper()
    if not name:
        continue
    if name == "EXIT":
        break
    btn = getattr(nxbt.Buttons, name, None)
    if btn is None:
        print("UNKNOWN_BUTTON " + name, flush=True)
        continue
    nx.press_buttons(idx, [btn])
    print("PRESSED " + name, flush=True)
print("DONE", flush=True)
