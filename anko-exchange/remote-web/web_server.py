#!/usr/bin/env python3
"""anko switch web controller server (VM side).

Serves index.html (Switch video via the browser's own camera access) and a
WebSocket endpoint that forwards browser keyboard input to a Nintendo Switch
through NXBT. Python standard library only, plus nxbt.

Run as root (Bluetooth):  sudo python3 web_server.py
Listens on 0.0.0.0:8080 (reach it from the Windows host through a VirtualBox
NAT forward: host 127.0.0.1:8080 -> guest 8080).

Browser -> server messages (JSON text):
  {"t":"press","b":"A"}                 tap a button (nxbt.Buttons name)
  {"t":"hold","b":"X","sec":1.2}        hold a button for sec seconds
                                        (e.g. Queen's Blood pass is hold-X)
  {"t":"down","b":"X"}                  latch a button down (toggle mode);
                                        the worker keeps re-pressing it
  {"t":"up","b":"X"}                    release a latched button
  {"t":"stick","s":"L","x":50,"y":-50}  hold a stick tilt (a repeater in the
                                        worker keeps re-issuing the tilt)
  {"t":"center","s":"L"}                release the stick to center
Server -> browser:
  {"type":"status","connected":true/false}
"""

import base64
import hashlib
import json
import os
import queue
import struct
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import nxbt

HOST = "0.0.0.0"
PORT = 8080
HERE = os.path.dirname(os.path.abspath(__file__))
WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

# ---------------- shared state ----------------
clients = set()
clients_lock = threading.Lock()
state = {"connected": False}
cmd_q = queue.Queue()
stick_state = {"L": (0, 0), "R": (0, 0)}
stick_lock = threading.Lock()


def broadcast(obj):
    data = json.dumps(obj)
    with clients_lock:
        dead = []
        for c in list(clients):
            try:
                c.send_text(data)
            except Exception:
                dead.append(c)
        for c in dead:
            clients.discard(c)


# ---------------- minimal websocket (RFC 6455, server side) ----------------
class WSConn:
    def __init__(self, sock):
        self.sock = sock
        self.buf = b""

    def read_exact(self, n):
        while len(self.buf) < n:
            chunk = self.sock.recv(65536)
            if not chunk:
                raise ConnectionError("closed")
            self.buf += chunk
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def read_message(self):
        payload = b""
        while True:
            h = self.read_exact(2)
            fin = h[0] & 0x80
            op = h[0] & 0x0F
            masked = h[1] & 0x80
            ln = h[1] & 0x7F
            if ln == 126:
                ln = struct.unpack(">H", self.read_exact(2))[0]
            elif ln == 127:
                ln = struct.unpack(">Q", self.read_exact(8))[0]
            mask = self.read_exact(4) if masked else None
            data = self.read_exact(ln) if ln else b""
            if mask:
                data = bytes(b ^ mask[i % 4] for i, b in enumerate(data))
            if op == 0x8:
                raise ConnectionError("close frame")
            if op == 0x9:  # ping -> pong
                self.send_frame(0xA, data)
                continue
            if op == 0xA:  # pong
                continue
            payload += data
            if fin:
                return payload.decode("utf-8", "replace")

    def send_frame(self, op, data):
        if isinstance(data, str):
            data = data.encode("utf-8")
        ln = len(data)
        if ln < 126:
            hdr = struct.pack(">BB", 0x80 | op, ln)
        elif ln < 65536:
            hdr = struct.pack(">BBH", 0x80 | op, 126, ln)
        else:
            hdr = struct.pack(">BBQ", 0x80 | op, 127, ln)
        self.sock.sendall(hdr + data)

    def send_text(self, s):
        self.send_frame(0x1, s)


def handle_message(text):
    try:
        m = json.loads(text)
    except Exception:
        return
    t = m.get("t")
    if t == "press":
        cmd_q.put(("press", str(m.get("b", ""))))
    elif t == "down":
        cmd_q.put(("down", str(m.get("b", ""))))
    elif t == "up":
        cmd_q.put(("up", str(m.get("b", ""))))
    elif t == "hold":
        try:
            sec = max(0.2, min(3.0, float(m.get("sec", 1.0))))
        except Exception:
            return
        cmd_q.put(("hold", str(m.get("b", "")), sec))
    elif t == "stick":
        side = "R" if m.get("s") == "R" else "L"
        try:
            x = max(-100, min(100, int(m.get("x", 0))))
            y = max(-100, min(100, int(m.get("y", 0))))
        except Exception:
            return
        with stick_lock:
            stick_state[side] = (x, y)
    elif t == "center":
        side = "R" if m.get("s") == "R" else "L"
        with stick_lock:
            stick_state[side] = (0, 0)
        cmd_q.put(("center", side))


# ---------------- http ----------------
class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def do_GET(self):
        if self.path == "/ws":
            self.upgrade_ws()
        elif self.path == "/" or self.path.startswith("/index"):
            try:
                with open(os.path.join(HERE, "index.html"), "rb") as f:
                    body = f.read()
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            except Exception as e:
                self.send_error(500, str(e))
        else:
            self.send_error(404)

    def upgrade_ws(self):
        key = self.headers.get("Sec-WebSocket-Key")
        if not key:
            self.send_error(400)
            return
        accept = base64.b64encode(
            hashlib.sha1((key + WS_GUID).encode()).digest()
        ).decode()
        self.send_response(101)
        self.send_header("Upgrade", "websocket")
        self.send_header("Connection", "Upgrade")
        self.send_header("Sec-WebSocket-Accept", accept)
        self.end_headers()
        self.close_connection = True
        conn = WSConn(self.connection)
        with clients_lock:
            clients.add(conn)
        try:
            conn.send_text(json.dumps(
                {"type": "status", "connected": state["connected"]}))
            while True:
                handle_message(conn.read_message())
        except Exception:
            pass
        finally:
            with clients_lock:
                clients.discard(conn)


# ---------------- nxbt worker (main thread) ----------------
def nxbt_worker():
    nx = nxbt.Nxbt()
    idx = nx.create_controller(nxbt.PRO_CONTROLLER)
    print("WAITING_FOR_CONNECTION", flush=True)
    nx.wait_for_connection(idx)
    state["connected"] = True
    print("CONNECTED", flush=True)
    broadcast({"type": "status", "connected": True})

    last_tilt = {"L": 0.0, "R": 0.0}
    latched = set()
    last_latch = 0.0
    while True:
        try:
            cmd = cmd_q.get(timeout=0.05)
            if cmd[0] == "press":
                name = cmd[1]
                btn = getattr(nxbt.Buttons, name, None)
                if btn is not None:
                    nx.press_buttons(idx, [btn], down=0.1, up=0.05, block=True)
                    print("PRESSED", name, flush=True)
                else:
                    print("UNKNOWN_BUTTON", name, flush=True)
            elif cmd[0] == "hold":
                name, sec = cmd[1], cmd[2]
                btn = getattr(nxbt.Buttons, name, None)
                if btn is not None:
                    nx.press_buttons(idx, [btn], down=sec, up=0.05,
                                     block=True)
                    print("HELD", name, sec, flush=True)
                else:
                    print("UNKNOWN_BUTTON", name, flush=True)
            elif cmd[0] == "down":
                name = cmd[1]
                if getattr(nxbt.Buttons, name, None) is not None:
                    latched.add(name)
                    print("LATCH_ON", name, sorted(latched), flush=True)
                else:
                    print("UNKNOWN_BUTTON", name, flush=True)
            elif cmd[0] == "up":
                name = cmd[1]
                latched.discard(name)
                print("LATCH_OFF", name, sorted(latched), flush=True)
            elif cmd[0] == "center":
                stick = "L_STICK" if cmd[1] == "L" else "R_STICK"
                try:
                    nx.clear_macros(idx)
                except Exception:
                    pass
                nx.tilt_stick(idx, stick, 0, 0, tilted=0.05, released=0.01,
                              block=True)
                print("CENTERED", cmd[1], flush=True)
        except queue.Empty:
            pass
        now = time.time()
        with stick_lock:
            snapshot = dict(stick_state)
        for side, (x, y) in snapshot.items():
            if (x, y) != (0, 0) and now - last_tilt[side] >= 0.14:
                stick = "L_STICK" if side == "L" else "R_STICK"
                nx.tilt_stick(idx, stick, x, y, tilted=0.16, released=0.01,
                              block=False)
                last_tilt[side] = now
        if latched and now - last_latch >= 0.14:
            btns = []
            for name in sorted(latched):
                b = getattr(nxbt.Buttons, name, None)
                if b is not None:
                    btns.append(b)
            if btns:
                nx.press_buttons(idx, btns, down=0.16, up=0.01, block=False)
            last_latch = now


def main():
    server = ThreadingHTTPServer((HOST, PORT), Handler)
    th = threading.Thread(target=server.serve_forever, daemon=True)
    th.start()
    print("HTTP listening on %s:%d" % (HOST, PORT), flush=True)
    nxbt_worker()


if __name__ == "__main__":
    main()
