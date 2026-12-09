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
  {"t":"session_start","label":"ff7"}   start a new input-log session file
  {"t":"session_end"}                   close the current session file
Server -> browser:
  {"type":"status","connected":true/false}

Input logging: every controller input is appended to a per-session file in
./logs/ as "[elapsed_seconds] description", elapsed measured from the
session start. Sessions are started/ended explicitly (anko decides);
if input arrives with no session open, one labelled "auto" is opened so
nothing is lost (also on controller connect).
"""

import base64
import datetime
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

# ---------------- session input logging ----------------
LOG_DIR = os.path.join(HERE, "logs")
JST = datetime.timezone(datetime.timedelta(hours=9))
log_lock = threading.Lock()
session = {"file": None, "path": None, "start_mono": 0.0, "count": 0,
           "label": ""}


def _log_write(text):
    f = session["file"]
    if f is None:
        return
    try:
        f.write(text + "\n")
        f.flush()
    except Exception:
        pass


def _end_session_locked():
    if session["file"] is None:
        return
    elapsed = time.monotonic() - session["start_mono"]
    _log_write("# session end: duration=%.1fs inputs=%d"
               % (elapsed, session["count"]))
    try:
        session["file"].close()
    except Exception:
        pass
    print("SESSION_END", session["path"], flush=True)
    session["file"] = None
    session["path"] = None


def _start_session_locked(label=""):
    if session["file"] is not None:
        _end_session_locked()
    os.makedirs(LOG_DIR, exist_ok=True)
    now = datetime.datetime.now(JST)
    safe = "".join(c for c in label if c.isalnum() or c in "-_")[:40]
    name = "session_" + now.strftime("%Y%m%d-%H%M%S") \
        + ("_" + safe if safe else "") + ".log"
    path = os.path.join(LOG_DIR, name)
    session["file"] = open(path, "a", encoding="utf-8")
    session["path"] = path
    session["start_mono"] = time.monotonic()
    session["count"] = 0
    session["label"] = label
    _log_write("# session start: %s JST label=%s"
               % (now.strftime("%Y-%m-%d %H:%M:%S"), label or "-"))
    print("SESSION_START", path, flush=True)


def start_session(label=""):
    with log_lock:
        _start_session_locked(label)


def end_session():
    with log_lock:
        _end_session_locked()


def log_input(desc):
    with log_lock:
        if session["file"] is None:
            _start_session_locked("auto")
        elapsed = time.monotonic() - session["start_mono"]
        session["count"] += 1
        _log_write("[%9.2f] %s" % (elapsed, desc))


def log_event(desc):
    with log_lock:
        if session["file"] is None:
            return
        elapsed = time.monotonic() - session["start_mono"]
        _log_write("[%9.2f] %s" % (elapsed, desc))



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
        log_input("press %s" % str(m.get("b", "")))
        cmd_q.put(("press", str(m.get("b", ""))))
    elif t == "down":
        log_input("down %s" % str(m.get("b", "")))
        cmd_q.put(("down", str(m.get("b", ""))))
    elif t == "up":
        log_input("up %s" % str(m.get("b", "")))
        cmd_q.put(("up", str(m.get("b", ""))))
    elif t == "hold":
        try:
            sec = max(0.2, min(3.0, float(m.get("sec", 1.0))))
        except Exception:
            return
        log_input("hold %s %.2f" % (str(m.get("b", "")), sec))
        cmd_q.put(("hold", str(m.get("b", "")), sec))
    elif t == "stick":
        side = "R" if m.get("s") == "R" else "L"
        try:
            x = max(-100, min(100, int(m.get("x", 0))))
            y = max(-100, min(100, int(m.get("y", 0))))
        except Exception:
            return
        log_input("stick %s x=%d y=%d" % (side, x, y))
        with stick_lock:
            stick_state[side] = (x, y)
    elif t == "center":
        side = "R" if m.get("s") == "R" else "L"
        log_input("center %s" % side)
        with stick_lock:
            stick_state[side] = (0, 0)
        cmd_q.put(("center", side))
    elif t == "session_start":
        start_session(str(m.get("label", "")))
    elif t == "session_end":
        end_session()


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
    with log_lock:
        if session["file"] is None:
            _start_session_locked("auto")
    log_event("# controller connected")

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
