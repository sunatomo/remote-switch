import sys

import nxbt

nx = nxbt.Nxbt()
try:
    print("ADAPTERS " + str(nx.get_available_adapters), flush=True)
except Exception as e:
    print("ADAPTERS_UNKNOWN " + str(e), flush=True)

indices = []
for i in range(2):
    idx = nx.create_controller(nxbt.PRO_CONTROLLER)
    indices.append(idx)
    print("CREATED %d INDEX %s" % (i + 1, idx), flush=True)

for i, idx in enumerate(indices):
    print("WAITING_FOR_CONNECTION %d" % (i + 1), flush=True)
    nx.wait_for_connection(idx)
    print("CONNECTED %d" % (i + 1), flush=True)

for line in sys.stdin:
    parts = line.strip().split()
    if not parts:
        continue
    head = parts[0].upper()
    if head == "EXIT":
        break
    if head in ("1", "2") and len(parts) >= 2:
        target = int(head)
        name = parts[1].upper()
    else:
        target = 1
        name = head
    btn = getattr(nxbt.Buttons, name, None)
    if btn is None:
        print("UNKNOWN_BUTTON " + name, flush=True)
        continue
    nx.press_buttons(indices[target - 1], [btn])
    print("PRESSED %d %s" % (target, name), flush=True)
print("DONE", flush=True)
