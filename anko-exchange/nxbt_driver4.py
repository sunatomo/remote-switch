import sys
import threading

import nxbt

# Switch 2 Bluetooth address (seen in btmon logs, 2026-12-05)
SWITCH_ADDR = "C8:48:05:2E:99:3B"

nx = nxbt.Nxbt()
idx = nx.create_controller(
    nxbt.PRO_CONTROLLER,
    reconnect_address=SWITCH_ADDR,
)
print("WAITING_FOR_CONNECTION", flush=True)
nx.wait_for_connection(idx)
print("CONNECTED", flush=True)


def hold_button(btn, seconds):
    nx.press_buttons(idx, [btn], down=seconds)


for line in sys.stdin:
    parts = line.strip().upper().split()
    if not parts:
        continue
    cmd = parts[0]
    if cmd == "EXIT":
        break
    if cmd == "TILT" and len(parts) == 4:
        x = int(parts[1])
        y = int(parts[2])
        secs = float(parts[3])
        nx.tilt_stick(idx, nxbt.Sticks.LEFT_STICK, x, y, tilted=secs)
        print("TILTED %d %d %.2f" % (x, y, secs), flush=True)
        continue
    if cmd == "DRAG" and len(parts) == 4:
        x = int(parts[1])
        y = int(parts[2])
        secs = float(parts[3])
        t = threading.Thread(target=hold_button, args=(nxbt.Buttons.A, secs))
        t.start()
        nx.tilt_stick(idx, nxbt.Sticks.LEFT_STICK, x, y, tilted=secs)
        t.join()
        print("DRAGGED %d %d %.2f" % (x, y, secs), flush=True)
        continue
    if cmd == "HOLD" and len(parts) == 3:
        btn = getattr(nxbt.Buttons, parts[1], None)
        if btn is None:
            print("UNKNOWN_BUTTON " + parts[1], flush=True)
            continue
        nx.press_buttons(idx, [btn], down=float(parts[2]))
        print("HELD " + parts[1], flush=True)
        continue
    btn = getattr(nxbt.Buttons, cmd, None)
    if btn is None:
        print("UNKNOWN_BUTTON " + cmd, flush=True)
        continue
    nx.press_buttons(idx, [btn])
    print("PRESSED " + cmd, flush=True)
print("DONE", flush=True)
