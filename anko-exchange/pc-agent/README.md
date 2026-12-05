# anko PC agent

A tiny "eyes + hands" server for the PC. The brain is Muse (anko) in chat;
this program only captures the desktop and executes mouse/keyboard input
on request. Same architecture as the Switch setup (switch-cam + NXBT driver),
with the input target swapped from a Bluetooth controller to the PC itself.

## Files

- `agent.ps1` — the server (PowerShell 5.1, no extra installs; uses ffmpeg for frames)
- `start-agent.bat` — double-click launcher
- `cam.html` — updated Switch camera page with a toggleable 10x10 grid overlay
  (cells A1..J10) so positions can be named precisely. Replaces the old
  cam.html in the switch-cam folder (back up the old one first).

## Run

1. Double-click `start-agent.bat`. A console window opens; the agent is up
   while that window stays open. Close the window to stop it.
2. Open http://127.0.0.1:9878/view in a browser tab and share the tab with
   anko. That page shows the latest desktop frame; anko reads positions
   from the grid (columns A-J, rows 1-10) or percentages.

## Endpoints (127.0.0.1:9878, localhost only)

- `GET /status` → `{ ok, screen: { w, h } }`
- `GET /frame` → JPEG of the primary desktop. `?grid=1` burns a 10x10 grid into the image.
- `GET /view` → small HTML viewer for /frame with an optional grid overlay.
- `POST /move` `{x, y}` — move mouse. x/y are percentages (0-100) of the primary screen.
- `POST /click` `{x, y, button?, double?}` — button: left (default) / right / middle.
- `POST /scroll` `{dy}` — mouse wheel, 120 per notch, negative scrolls down.
- `POST /key` `{keys}` — SendKeys syntax, e.g. `ENTER`, `%{TAB}` (Alt+Tab), `^c`, `{F5}`.
- `POST /type` `{text}` — type plain text. Non-ASCII text goes via clipboard paste (Ctrl+V).

## Notes / limits

- Localhost only, but anything running on this PC can call it: only run it
  while anko is operating, and close it afterwards.
- Primary monitor only.
- anko's decision loop takes seconds: fine for slow/turn-based software,
  not for real-time action.
- Detection strategy on this PC (no GPU): anko reads the grid first,
  template matching (OpenCV) for known icons if needed, heavyweight
  grounding models only as a last resort.
