# pc-agent (Switch eyes only)

Small resident server on ゆうな's PC that gives あんこ (Muse) "eyes" for the
Nintendo Switch ONLY: it serves frames from the HDMI capture device
("USB Video", MS2109) over HTTP on 127.0.0.1:9878.

Scope decision (ゆうな, 2026-12-06): Switch video only. Capturing or
controlling the whole PC desktop is NOT allowed, so v2 removed the desktop
capture (gdigrab) and every mouse/keyboard endpoint. Controller input for
the Switch stays with NXBT (separate stack in the Ubuntu VM).

## Files

- `agent.ps1` — the server (PowerShell 5.1, ASCII-only, needs ffmpeg on PATH).
- `start-agent.bat` — double-click launcher. Closing its console window stops the agent.
- `cam.html` — switch-cam viewer page (served separately on :9877 by switch-cam's
  server.ps1) with a toggleable 10x10 grid overlay (cells A1-J10).

## Endpoints (agent.ps1, http://127.0.0.1:9878)

- `GET /status` → `{"ok":true,"source":"USB Video"}`
- `GET /frame` → one JPEG frame from the capture device. `?grid=1` burns a
  10x10 yellow grid into the image.
- `GET /view` → minimal viewer page for /frame (auto-reload 5s, `?grid=1` supported).

There are intentionally NO control endpoints.

## Safety notes

- Binds to 127.0.0.1 only (not reachable from the LAN), but any local process
  can call it while it runs. Run it only while operating; close the window after.
- Frames show only what the capture device sees (the Switch screen).
