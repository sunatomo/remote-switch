# ============================================================
#  PowerShell Proxy - Windows standard runtime edition
#  No Node.js. No Java. Only Windows PowerShell 5.1 + .NET Framework,
#  both preinstalled on Windows 10.
#
#  Browser (line terminal) <--WebSocket--> this script (HttpListener)
#       tab 1                                   +-- powershell.exe #1
#       tab 2                                   +-- powershell.exe #2
#       tab N (as many as you like)             +-- powershell.exe #N
#
#  One WebSocket connection = one powershell.exe process (pipe mode).
#  Run:  powershell -ExecutionPolicy Bypass -File .\server.ps1
#  Open: http://localhost:9876
#
#  Programmatic API (v2):
#    POST /exec  body = PowerShell text, or JSON {"command":"...","timeout":120}
#                returns JSON {"output","error","exitCode","timedOut","truncated"}
#                Stateless: fresh process per request, default timeout 60s (max 600s).
#    GET  /health  returns {"status":"ok"}
#
#  Media viewer (v3):
#    GET  /media?path=<full local path>  serves one image or video file
#                (jpg/jpeg/png/gif/webp/bmp, mp4/webm/mov/m4v only),
#                with HTTP Range support so videos can seek.
#    UI: the "+ New viewer" button opens a viewer tab with a PATH
#                input and a View button (image -> <img>, video -> <video>).
#
#  NOTE: This file is ASCII only on purpose. Windows PowerShell 5.1
#  reads a BOM-less .ps1 file in the legacy code page (CP932 on
#  Japanese Windows), so non-ASCII text here could get garbled.
# ============================================================

param([int]$Port = 9876)

$ErrorActionPreference = 'Stop'

# ---------- Browser UI (single page, line-mode terminal) ----------
$html = @'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>PowerShell Proxy :9876 (Windows standard)</title>
<style>
  * { box-sizing: border-box; }
  html, body { height: 100%; margin: 0; background: #0c0c0c; color: #cccccc;
    font-family: Consolas, "Cascadia Mono", monospace; }
  body { display: flex; flex-direction: column; }
  header { display: flex; align-items: center; gap: 8px; padding: 6px 10px;
    background: #1f1f1f; border-bottom: 1px solid #3c3c3c; flex: 0 0 auto;
    font-family: "Segoe UI", sans-serif; }
  header .title { font-size: 13px; color: #9cdcfe; white-space: nowrap; }
  header .note { font-size: 11px; color: #888; white-space: nowrap; }
  #tabs { display: flex; gap: 4px; flex-wrap: wrap; align-items: center; }
  .tab { display: flex; align-items: center; gap: 6px; padding: 4px 8px; cursor: pointer;
    background: #2d2d2d; border: 1px solid #3c3c3c; border-radius: 4px; font-size: 12px; }
  .tab.active { background: #0c0c0c; color: #fff; }
  .tab .dot { width: 8px; height: 8px; border-radius: 50%; background: #888; }
  .tab .dot.on { background: #4ec9b0; }
  .tab .close { color: #999; padding: 0 2px; }
  .tab .close:hover { color: #f66; }
  button { background: #0e639c; color: #fff; border: none; border-radius: 4px;
    padding: 5px 12px; font-size: 12px; cursor: pointer; white-space: nowrap; }
  button:hover { background: #1177bb; }
  #terms { flex: 1 1 auto; position: relative; min-height: 0; }
  .term { position: absolute; inset: 0; display: none; flex-direction: column; }
  .term.active { display: flex; }
  .out { flex: 1 1 auto; overflow-y: auto; padding: 8px 10px; white-space: pre-wrap;
    word-break: break-all; font-size: 14px; line-height: 1.35; }
  .inrow { flex: 0 0 auto; display: flex; align-items: center; gap: 6px;
    padding: 6px 10px; border-top: 1px solid #3c3c3c; background: #1a1a1a; }
  .prompt { color: #4ec9b0; font-size: 14px; white-space: nowrap; }
  .cmd { flex: 1 1 auto; background: #0c0c0c; color: #fff; border: 1px solid #3c3c3c;
    border-radius: 4px; padding: 6px 8px; font: inherit; font-size: 14px; outline: none; }
  .cmd:focus { border-color: #0e639c; }
  .vrow { flex: 0 0 auto; display: flex; align-items: center; gap: 6px;
    padding: 6px 10px; border-bottom: 1px solid #3c3c3c; background: #1a1a1a; }
  .vpath { flex: 1 1 auto; background: #0c0c0c; color: #fff; border: 1px solid #3c3c3c;
    border-radius: 4px; padding: 6px 8px; font: inherit; font-size: 13px; outline: none; }
  .vpath:focus { border-color: #0e639c; }
  .vbody { flex: 1 1 auto; display: flex; align-items: center; justify-content: center;
    overflow: auto; padding: 8px; min-height: 0; }
  .vbody img, .vbody video { max-width: 100%; max-height: 100%; object-fit: contain; }
  .vmsg { color: #888; font-size: 13px; white-space: pre-wrap; word-break: break-all; }
  .vmsg.err { color: #f66; }
</style>
</head>
<body>
<header>
  <span class="title">PS Proxy :9876</span>
  <div id="tabs"></div>
  <button id="newBtn">+ New terminal</button>
  <button id="newViewerBtn">+ New viewer</button>
  <span class="note">line mode: 1 command per line / Up-Down: history / close tab = kill process</span>
</header>
<div id="terms"></div>
<script>
(function () {
  var tabsEl = document.getElementById('tabs');
  var termsEl = document.getElementById('terms');
  var terminals = {};
  var viewers = {};
  var seq = 0;
  var vseq = 0;
  var activeId = null;
  var SENTINEL = '__PSPROXY_PROMPT__';

  function activate(id) {
    activeId = id;
    for (var k in terminals) {
      terminals[k].wrap.className = 'term' + (k == id ? ' active' : '');
      terminals[k].tab.className = 'tab' + (k == id ? ' active' : '');
    }
    for (var v in viewers) {
      viewers[v].wrap.className = 'term' + (v == id ? ' active' : '');
      viewers[v].tab.className = 'tab' + (v == id ? ' active' : '');
    }
    if (terminals[id]) terminals[id].input.focus();
    else if (viewers[id]) viewers[id].input.focus();
  }

  function closeTerminal(id) {
    var e = terminals[id];
    if (!e) return;
    try { e.ws.close(); } catch (x) {}
    e.wrap.parentNode.removeChild(e.wrap);
    e.tab.parentNode.removeChild(e.tab);
    delete terminals[id];
    if (activeId == id) {
      var keys = Object.keys(terminals);
      if (keys.length) activate(keys[0]); else createTerminal();
    }
  }

  function append(e, text) {
    e.out.textContent += text;
    e.out.scrollTop = e.out.scrollHeight;
  }

  function handleData(e, data) {
    // A chunk may contain the prompt sentinel line: hide it, use it as the prompt.
    var re = new RegExp(SENTINEL + '([^\\r\\n]*)', 'g');
    var cleaned = data.replace(re, function (m, path) {
      e.promptEl.textContent = 'PS ' + path + '>';
      return '';
    });
    if (cleaned) append(e, cleaned);
  }

  function createTerminal() {
    var id = ++seq;

    var tab = document.createElement('div');
    tab.className = 'tab';
    tab.innerHTML = '<span class="dot"></span><span>PS ' + id + '</span><span class="close">x</span>';
    tabsEl.appendChild(tab);

    var wrap = document.createElement('div');
    wrap.className = 'term';
    wrap.innerHTML =
      '<div class="out"></div>' +
      '<div class="inrow"><span class="prompt">PS&gt;</span>' +
      '<input class="cmd" type="text" autocomplete="off" spellcheck="false" placeholder="type a PowerShell command and press Enter"></div>';
    termsEl.appendChild(wrap);

    var e = {
      tab: tab, wrap: wrap,
      out: wrap.querySelector('.out'),
      promptEl: wrap.querySelector('.prompt'),
      input: wrap.querySelector('.cmd'),
      history: [], histIdx: -1, ws: null
    };
    terminals[id] = e;

    tab.addEventListener('click', function (ev) {
      if (ev.target.className === 'close') closeTerminal(id); else activate(id);
    });

    var proto = location.protocol === 'https:' ? 'wss:' : 'ws:';
    var ws = new WebSocket(proto + '//' + location.host + '/ws');
    e.ws = ws;
    ws.addEventListener('open', function () { tab.querySelector('.dot').className = 'dot on'; });
    ws.addEventListener('message', function (ev) { handleData(e, ev.data); });
    ws.addEventListener('close', function () {
      tab.querySelector('.dot').className = 'dot';
      append(e, '\n[disconnected]\n');
    });
    ws.addEventListener('error', function () {
      append(e, '\n[connection error: is server.ps1 running?]\n');
    });

    e.input.addEventListener('keydown', function (ev) {
      if (ev.key === 'Enter') {
        var line = e.input.value;
        e.input.value = '';
        e.histIdx = -1;
        var lower = line.replace(/^\s+|\s+$/g, '').toLowerCase();
        if (lower === 'cls' || lower === 'clear') { e.out.textContent = ''; return; }
        append(e, e.promptEl.textContent + ' ' + line + '\n');
        if (line.replace(/\s+/g, '') !== '') { e.history.unshift(line); }
        if (ws.readyState === WebSocket.OPEN) ws.send(line);
      } else if (ev.key === 'ArrowUp') {
        ev.preventDefault();
        if (e.histIdx + 1 < e.history.length) { e.histIdx++; e.input.value = e.history[e.histIdx]; }
      } else if (ev.key === 'ArrowDown') {
        ev.preventDefault();
        if (e.histIdx > 0) { e.histIdx--; e.input.value = e.history[e.histIdx]; }
        else { e.histIdx = -1; e.input.value = ''; }
      }
    });

    e.out.addEventListener('click', function () { e.input.focus(); });
    activate(id);
  }

  function closeViewer(id) {
    var e = viewers[id];
    if (!e) return;
    e.wrap.parentNode.removeChild(e.wrap);
    e.tab.parentNode.removeChild(e.tab);
    delete viewers[id];
    if (activeId == id) {
      var keys = Object.keys(terminals);
      var vkeys = Object.keys(viewers);
      if (keys.length) activate(keys[0]);
      else if (vkeys.length) activate(vkeys[0]);
      else createTerminal();
    }
  }

  function createViewer() {
    var id = 'v' + (++vseq);

    var tab = document.createElement('div');
    tab.className = 'tab';
    tab.innerHTML = '<span>Viewer ' + vseq + '</span><span class="close">x</span>';
    tabsEl.appendChild(tab);

    var wrap = document.createElement('div');
    wrap.className = 'term';
    wrap.innerHTML =
      '<div class="vrow">' +
      '<input class="vpath" type="text" autocomplete="off" spellcheck="false" ' +
      'placeholder="full path, e.g. D:\\Captures\\frame.jpg or D:\\Captures\\clip.mp4">' +
      '<button class="vbtn">View</button></div>' +
      '<div class="vbody"><span class="vmsg">Enter a PATH and press View.</span></div>';
    termsEl.appendChild(wrap);

    var e = {
      tab: tab, wrap: wrap,
      input: wrap.querySelector('.vpath'),
      body: wrap.querySelector('.vbody')
    };
    viewers[id] = e;

    tab.addEventListener('click', function (ev) {
      if (ev.target.className === 'close') closeViewer(id); else activate(id);
    });

    function show() {
      var path = e.input.value.replace(/^\s+|\s+$/g, '');
      e.body.innerHTML = '';
      if (!path) {
        e.body.innerHTML = '<span class="vmsg err">PATH is empty.</span>';
        return;
      }
      var clean = path.split('?')[0].split('#')[0];
      var dot = clean.lastIndexOf('.');
      var ext = dot >= 0 ? clean.substring(dot + 1).toLowerCase() : '';
      var url = '/media?path=' + encodeURIComponent(path);
      var msg = document.createElement('span');
      msg.className = 'vmsg err';
      if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp'].indexOf(ext) >= 0) {
        var img = document.createElement('img');
        img.alt = path;
        img.addEventListener('error', function () {
          e.body.innerHTML = '';
          msg.textContent = 'Could not load image. Check the PATH and that the file is an allowed image type.\n' + path;
          e.body.appendChild(msg);
        });
        img.src = url;
        e.body.appendChild(img);
      } else if (['mp4', 'webm', 'mov', 'm4v'].indexOf(ext) >= 0) {
        var vid = document.createElement('video');
        vid.controls = true;
        vid.autoplay = false;
        vid.addEventListener('error', function () {
          e.body.innerHTML = '';
          msg.textContent = 'Could not load video. Check the PATH and that the browser can play this format (mp4/webm work best).\n' + path;
          e.body.appendChild(msg);
        });
        vid.src = url;
        e.body.appendChild(vid);
      } else {
        msg.textContent = 'Unsupported file type: .' + ext + '\nAllowed: jpg jpeg png gif webp bmp / mp4 webm mov m4v';
        e.body.appendChild(msg);
      }
    }

    wrap.querySelector('.vbtn').addEventListener('click', show);
    e.input.addEventListener('keydown', function (ev) {
      if (ev.key === 'Enter') show();
    });

    activate(id);
  }

  document.getElementById('newBtn').addEventListener('click', createTerminal);
  document.getElementById('newViewerBtn').addEventListener('click', createViewer);
  createTerminal();
})();
</script>
</body>
</html>
'@

# ---------- Server core (C#, compiled in memory by Add-Type) ----------
# Written in C# 5 style: Windows PowerShell 5.1's Add-Type uses the
# .NET Framework compiler. No async/await sugar beyond .Result/.Wait,
# no string interpolation, no null-conditional operator.
$cs = @'
using System;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.WebSockets;
using System.Text;
using System.Threading;

namespace PsProxy
{
    public static class Server
    {
        public static void Start(int port, string html)
        {
            HttpListener listener = new HttpListener();
            listener.Prefixes.Add("http://localhost:" + port + "/");
            try
            {
                listener.Start();
            }
            catch (HttpListenerException ex)
            {
                Console.WriteLine("[ps-proxy] FAILED to start listening: " + ex.Message);
                Console.WriteLine("[ps-proxy] If this is 'Access is denied', run ONE of these once:");
                Console.WriteLine("[ps-proxy]   (a) Right-click start.bat -> Run as administrator, or");
                Console.WriteLine("[ps-proxy]   (b) In an admin cmd window:");
                Console.WriteLine("[ps-proxy]       netsh http add urlacl url=http://localhost:" + port + "/ user=%USERNAME%");
                throw;
            }
            Console.WriteLine("");
            Console.WriteLine("  PowerShell Proxy (Windows standard runtime) started");
            Console.WriteLine("  Open in your browser -> http://localhost:" + port);
            Console.WriteLine("  Stop: Ctrl+C in this window");
            Console.WriteLine("");

            int nextId = 0;
            while (true)
            {
                HttpListenerContext ctx;
                try { ctx = listener.GetContext(); }
                catch { break; }

                string path = ctx.Request.Url.AbsolutePath;
                if (ctx.Request.IsWebSocketRequest && path == "/ws")
                {
                    int id = ++nextId;
                    HttpListenerContext captured = ctx;
                    Thread t = new Thread(new ThreadStart(delegate { HandleTerminal(captured, id); }));
                    t.IsBackground = true;
                    t.Start();
                }
                else if (ctx.Request.HttpMethod == "GET" && (path == "/" || path == "/index.html"))
                {
                    byte[] buf = Encoding.UTF8.GetBytes(html);
                    ctx.Response.ContentType = "text/html; charset=utf-8";
                    ctx.Response.ContentLength64 = buf.Length;
                    ctx.Response.OutputStream.Write(buf, 0, buf.Length);
                    ctx.Response.OutputStream.Close();
                }
                else if (ctx.Request.HttpMethod == "POST" && path == "/exec")
                {
                    HttpListenerContext capturedExec = ctx;
                    Thread te = new Thread(new ThreadStart(delegate { HandleExec(capturedExec); }));
                    te.IsBackground = true;
                    te.Start();
                }
                else if (ctx.Request.HttpMethod == "GET" && path == "/media")
                {
                    HttpListenerContext capturedMedia = ctx;
                    Thread tm = new Thread(new ThreadStart(delegate { HandleMedia(capturedMedia); }));
                    tm.IsBackground = true;
                    tm.Start();
                }
                else if (ctx.Request.HttpMethod == "GET" && path == "/health")
                {
                    byte[] hb = Encoding.UTF8.GetBytes("{\"status\":\"ok\"}");
                    ctx.Response.ContentType = "application/json; charset=utf-8";
                    ctx.Response.ContentLength64 = hb.Length;
                    ctx.Response.OutputStream.Write(hb, 0, hb.Length);
                    ctx.Response.OutputStream.Close();
                }
                else
                {
                    ctx.Response.StatusCode = 404;
                    ctx.Response.OutputStream.Close();
                }
            }
        }

        private static void WriteCommand(Process p, string line)
        {
            p.StandardInput.WriteLine(line);
            p.StandardInput.Flush();
        }

        private static void WritePrompt(Process p)
        {
            WriteCommand(p, "Write-Output ('__PSPROXY_PROMPT__' + (Get-Location).Path)");
        }

        // ---------- POST /exec : one-shot command execution, JSON in/out ----------
        // Request body: raw PowerShell text, OR JSON {"command":"...","timeout":120}
        // Response:     {"output":"...","error":"...","exitCode":0,"timedOut":false,"truncated":false}
        // Stateless: a fresh powershell.exe process per request (unlike /ws sessions).
        private static string EscapeJson(string s)
        {
            if (s == null) return "";
            StringBuilder sb = new StringBuilder();
            for (int i = 0; i < s.Length; i++)
            {
                char c = s[i];
                if (c == '"') sb.Append("\\\"");
                else if (c == '\\') sb.Append("\\\\");
                else if (c == '\n') sb.Append("\\n");
                else if (c == '\r') sb.Append("\\r");
                else if (c == '\t') sb.Append("\\t");
                else if (c < 0x20) sb.Append(string.Format("\\u{0:x4}", (int)c));
                else sb.Append(c);
            }
            return sb.ToString();
        }

        private static string ExtractJsonString(string json, string key)
        {
            string pat = "\"" + key + "\"";
            int i = json.IndexOf(pat, StringComparison.Ordinal);
            if (i < 0) return null;
            int colon = json.IndexOf(':', i + pat.Length);
            if (colon < 0) return null;
            int j = colon + 1;
            while (j < json.Length && (json[j] == ' ' || json[j] == '\t' || json[j] == '\r' || json[j] == '\n')) j++;
            if (j >= json.Length || json[j] != '"') return null;
            j++;
            StringBuilder sb = new StringBuilder();
            while (j < json.Length)
            {
                char c = json[j];
                if (c == '"') return sb.ToString();
                if (c == '\\' && j + 1 < json.Length)
                {
                    char e = json[j + 1];
                    if (e == 'n') { sb.Append('\n'); j += 2; }
                    else if (e == 'r') { sb.Append('\r'); j += 2; }
                    else if (e == 't') { sb.Append('\t'); j += 2; }
                    else if (e == 'u' && j + 5 < json.Length)
                    {
                        int code;
                        if (int.TryParse(json.Substring(j + 2, 4),
                            System.Globalization.NumberStyles.HexNumber, null, out code))
                        {
                            sb.Append((char)code);
                            j += 6;
                        }
                        else { sb.Append(e); j += 2; }
                    }
                    else { sb.Append(e); j += 2; }
                }
                else { sb.Append(c); j++; }
            }
            return sb.ToString();
        }

        private static int ExtractJsonInt(string json, string key, int defValue)
        {
            string pat = "\"" + key + "\"";
            int i = json.IndexOf(pat, StringComparison.Ordinal);
            if (i < 0) return defValue;
            int colon = json.IndexOf(':', i + pat.Length);
            if (colon < 0) return defValue;
            int j = colon + 1;
            while (j < json.Length && (json[j] == ' ' || json[j] == '\t')) j++;
            int start = j;
            if (j < json.Length && json[j] == '-') j++;
            while (j < json.Length && json[j] >= '0' && json[j] <= '9') j++;
            if (j == start) return defValue;
            int v;
            if (int.TryParse(json.Substring(start, j - start), out v)) return v;
            return defValue;
        }

        private static void HandleExec(HttpListenerContext ctx)
        {
            string output = "";
            string error = "";
            int exitCode = -1;
            bool timedOut = false;
            bool truncated = false;
            int statusCode = 200;
            try
            {
                string body;
                using (StreamReader reader = new StreamReader(ctx.Request.InputStream, Encoding.UTF8))
                {
                    body = reader.ReadToEnd();
                }

                string command = body;
                int timeoutSec = 60;
                string trimmed = body.TrimStart();
                if (trimmed.StartsWith("{"))
                {
                    command = ExtractJsonString(body, "command");
                    if (command == null) command = ExtractJsonString(body, "script");
                    if (command == null) command = "";
                    timeoutSec = ExtractJsonInt(body, "timeout", 60);
                }
                if (timeoutSec < 1) timeoutSec = 1;
                if (timeoutSec > 600) timeoutSec = 600;

                if (command == null || command.Trim().Length == 0)
                {
                    statusCode = 400;
                    error = "empty command";
                }
                else
                {
                    Console.WriteLine("[ps-proxy] /exec (" + timeoutSec + "s): " +
                        (command.Length > 80 ? command.Substring(0, 80) + "..." : command));
                    RunExec(command, timeoutSec, ref output, ref error, ref exitCode, ref timedOut);
                }
            }
            catch (Exception ex)
            {
                statusCode = 500;
                error = ex.Message;
            }

            const int Cap = 200000;
            if (output.Length > Cap) { output = output.Substring(0, Cap) + "\n...[truncated]"; truncated = true; }
            if (error.Length > Cap) { error = error.Substring(0, Cap) + "\n...[truncated]"; truncated = true; }

            string json = "{\"output\":\"" + EscapeJson(output) + "\",\"error\":\"" + EscapeJson(error) +
                "\",\"exitCode\":" + exitCode + ",\"timedOut\":" + (timedOut ? "true" : "false") +
                ",\"truncated\":" + (truncated ? "true" : "false") + "}";
            try
            {
                byte[] buf = Encoding.UTF8.GetBytes(json);
                ctx.Response.StatusCode = statusCode;
                ctx.Response.ContentType = "application/json; charset=utf-8";
                ctx.Response.ContentLength64 = buf.Length;
                ctx.Response.OutputStream.Write(buf, 0, buf.Length);
                ctx.Response.OutputStream.Close();
            }
            catch { }
        }

        private static void RunExec(string command, int timeoutSec,
            ref string output, ref string error, ref int exitCode, ref bool timedOut)
        {
            string file = Path.Combine(Path.GetTempPath(),
                "psproxy_" + Guid.NewGuid().ToString("N") + ".ps1");
            Process p = null;
            try
            {
                // UTF-8 with BOM, so Windows PowerShell 5.1 reads non-ASCII scripts correctly.
                File.WriteAllText(file, command, new UTF8Encoding(true));

                StringBuilder outSb = new StringBuilder();
                StringBuilder errSb = new StringBuilder();

                p = new Process();
                p.StartInfo.FileName = "powershell.exe";
                p.StartInfo.Arguments = "-NoLogo -NoProfile -ExecutionPolicy Bypass -File \"" + file + "\"";
                p.StartInfo.UseShellExecute = false;
                p.StartInfo.RedirectStandardInput = true;
                p.StartInfo.RedirectStandardOutput = true;
                p.StartInfo.RedirectStandardError = true;
                p.StartInfo.CreateNoWindow = true;
                p.StartInfo.StandardOutputEncoding = Encoding.UTF8;
                p.StartInfo.StandardErrorEncoding = Encoding.UTF8;
                p.StartInfo.WorkingDirectory =
                    Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
                p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e)
                {
                    if (e.Data != null) { lock (outSb) { outSb.Append(e.Data); outSb.Append("\n"); } }
                };
                p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e)
                {
                    if (e.Data != null) { lock (errSb) { errSb.Append(e.Data); errSb.Append("\n"); } }
                };

                p.Start();
                try { p.StandardInput.Close(); } catch { }
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();

                bool finished = p.WaitForExit(timeoutSec * 1000);
                if (!finished)
                {
                    timedOut = true;
                    try { p.Kill(); } catch { }
                }
                try { p.WaitForExit(); } catch { }
                try { exitCode = p.ExitCode; } catch { exitCode = -1; }

                lock (outSb) { output = outSb.ToString(); }
                lock (errSb) { error = errSb.ToString(); }
            }
            finally
            {
                try { if (p != null) p.Dispose(); } catch { }
                try { if (File.Exists(file)) File.Delete(file); } catch { }
            }
        }

        // ---------- GET /media?path=... : serve one local image/video file ----------
        // Allowlist of extensions only. HTTP Range is supported so the
        // browser can seek in videos. The listener is localhost-only.
        private static string MediaContentType(string ext)
        {
            if (ext == ".jpg" || ext == ".jpeg") return "image/jpeg";
            if (ext == ".png") return "image/png";
            if (ext == ".gif") return "image/gif";
            if (ext == ".webp") return "image/webp";
            if (ext == ".bmp") return "image/bmp";
            if (ext == ".mp4" || ext == ".m4v") return "video/mp4";
            if (ext == ".webm") return "video/webm";
            if (ext == ".mov") return "video/quicktime";
            return null;
        }

        private static void SendText(HttpListenerContext ctx, int status, string text)
        {
            try
            {
                byte[] buf = Encoding.UTF8.GetBytes(text);
                ctx.Response.StatusCode = status;
                ctx.Response.ContentType = "text/plain; charset=utf-8";
                ctx.Response.ContentLength64 = buf.Length;
                ctx.Response.OutputStream.Write(buf, 0, buf.Length);
                ctx.Response.OutputStream.Close();
            }
            catch { }
        }

        private static void HandleMedia(HttpListenerContext ctx)
        {
            FileStream fs = null;
            try
            {
                string raw = ctx.Request.QueryString["path"];
                if (raw == null || raw.Trim().Length == 0)
                {
                    SendText(ctx, 400, "missing path");
                    return;
                }
                string full;
                try { full = Path.GetFullPath(raw.Trim()); }
                catch { SendText(ctx, 400, "bad path"); return; }

                string ext = Path.GetExtension(full).ToLowerInvariant();
                string ctype = MediaContentType(ext);
                if (ctype == null)
                {
                    SendText(ctx, 403, "file type not allowed: " + ext);
                    return;
                }
                if (!File.Exists(full))
                {
                    SendText(ctx, 404, "file not found: " + full);
                    return;
                }

                Console.WriteLine("[ps-proxy] /media: " + full);

                long fileLen = new FileInfo(full).Length;
                long start = 0;
                long end = fileLen - 1;
                bool isRange = false;

                string range = ctx.Request.Headers["Range"];
                if (range != null && range.StartsWith("bytes="))
                {
                    string spec = range.Substring(6);
                    int dash = spec.IndexOf('-');
                    if (dash >= 0)
                    {
                        string sPart = spec.Substring(0, dash).Trim();
                        string ePart = spec.Substring(dash + 1).Trim();
                        long sVal, eVal;
                        if (sPart.Length == 0)
                        {
                            if (long.TryParse(ePart, out eVal) && eVal > 0)
                            {
                                start = fileLen - eVal;
                                if (start < 0) start = 0;
                                end = fileLen - 1;
                                isRange = true;
                            }
                        }
                        else if (long.TryParse(sPart, out sVal))
                        {
                            start = sVal;
                            if (ePart.Length > 0 && long.TryParse(ePart, out eVal)) end = eVal;
                            if (end >= fileLen) end = fileLen - 1;
                            isRange = true;
                        }
                    }
                }
                if (start < 0) start = 0;
                if (fileLen == 0 || end < start || start >= fileLen)
                {
                    ctx.Response.StatusCode = 416;
                    ctx.Response.Headers["Content-Range"] = "bytes */" + fileLen;
                    ctx.Response.ContentLength64 = 0;
                    ctx.Response.OutputStream.Close();
                    return;
                }

                long len = end - start + 1;
                ctx.Response.StatusCode = isRange ? 206 : 200;
                ctx.Response.ContentType = ctype;
                ctx.Response.Headers["Accept-Ranges"] = "bytes";
                if (isRange)
                {
                    ctx.Response.Headers["Content-Range"] =
                        "bytes " + start + "-" + end + "/" + fileLen;
                }
                ctx.Response.ContentLength64 = len;

                fs = new FileStream(full, FileMode.Open, FileAccess.Read, FileShare.ReadWrite);
                fs.Seek(start, SeekOrigin.Begin);
                byte[] buffer = new byte[65536];
                long remaining = len;
                while (remaining > 0)
                {
                    int want = (int)Math.Min((long)buffer.Length, remaining);
                    int read = fs.Read(buffer, 0, want);
                    if (read <= 0) break;
                    ctx.Response.OutputStream.Write(buffer, 0, read);
                    remaining -= read;
                }
                ctx.Response.OutputStream.Close();
            }
            catch (Exception ex)
            {
                Console.WriteLine("[ps-proxy] /media error: " + ex.Message);
                try { ctx.Response.StatusCode = 500; ctx.Response.OutputStream.Close(); } catch { }
            }
            finally
            {
                try { if (fs != null) fs.Close(); } catch { }
            }
        }

        private static void HandleTerminal(HttpListenerContext ctx, int id)
        {
            WebSocket ws = null;
            Process p = null;
            BlockingCollection<string> outQueue = new BlockingCollection<string>();
            try
            {
                HttpListenerWebSocketContext wsCtx = ctx.AcceptWebSocketAsync(null).Result;
                ws = wsCtx.WebSocket;
                Console.WriteLine("[ps-proxy] terminal #" + id + " started");

                p = new Process();
                p.StartInfo.FileName = "powershell.exe";
                p.StartInfo.Arguments = "-NoLogo -NoExit -ExecutionPolicy Bypass -Command -";
                p.StartInfo.UseShellExecute = false;
                p.StartInfo.RedirectStandardInput = true;
                p.StartInfo.RedirectStandardOutput = true;
                p.StartInfo.RedirectStandardError = true;
                p.StartInfo.CreateNoWindow = true;
                p.StartInfo.StandardOutputEncoding = Encoding.UTF8;
                p.StartInfo.StandardErrorEncoding = Encoding.UTF8;
                p.StartInfo.WorkingDirectory =
                    Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);

                Process proc = p;
                p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e)
                {
                    if (e.Data != null)
                    {
                        try { outQueue.Add(e.Data + "\n"); } catch { }
                    }
                };
                p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e)
                {
                    if (e.Data != null)
                    {
                        try { outQueue.Add(e.Data + "\n"); } catch { }
                    }
                };

                p.Start();
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();

                WriteCommand(p, "[Console]::OutputEncoding = [System.Text.Encoding]::UTF8; $OutputEncoding = [System.Text.Encoding]::UTF8; chcp 65001 > $null");
                WritePrompt(p);

                WebSocket socket = ws;
                Thread sender = new Thread(new ThreadStart(delegate
                {
                    while (socket.State == WebSocketState.Open)
                    {
                        string msg;
                        try { msg = outQueue.Take(); }
                        catch { break; }
                        byte[] bytes = Encoding.UTF8.GetBytes(msg);
                        try
                        {
                            socket.SendAsync(new ArraySegment<byte>(bytes),
                                WebSocketMessageType.Text, true, CancellationToken.None).Wait();
                        }
                        catch { break; }
                    }
                }));
                sender.IsBackground = true;
                sender.Start();

                byte[] buffer = new byte[8192];
                StringBuilder sb = new StringBuilder();
                while (ws.State == WebSocketState.Open)
                {
                    WebSocketReceiveResult r;
                    try
                    {
                        r = ws.ReceiveAsync(new ArraySegment<byte>(buffer), CancellationToken.None).Result;
                    }
                    catch { break; }
                    if (r.MessageType == WebSocketMessageType.Close) break;
                    if (r.Count > 0) sb.Append(Encoding.UTF8.GetString(buffer, 0, r.Count));
                    if (r.EndOfMessage)
                    {
                        string line = sb.ToString();
                        sb.Length = 0;
                        line = line.TrimEnd(new char[] { '\r', '\n' });
                        if (proc.HasExited) break;
                        WriteCommand(proc, line);
                        WritePrompt(proc);
                    }
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine("[ps-proxy] terminal #" + id + " error: " + ex.Message);
            }
            finally
            {
                try { if (p != null && !p.HasExited) p.Kill(); } catch { }
                try { if (p != null) p.Dispose(); } catch { }
                try { if (ws != null) ws.Dispose(); } catch { }
                Console.WriteLine("[ps-proxy] terminal #" + id + " ended");
            }
        }
    }
}
'@

if (-not ([System.Management.Automation.PSTypeName]'PsProxy.Server').Type) {
    Add-Type -TypeDefinition $cs -Language CSharp
}

try {
    [PsProxy.Server]::Start($Port, $html)
} catch {
    Write-Host ""
    Write-Host "[ps-proxy] Server stopped with an error:" -ForegroundColor Red
    Write-Host $_.Exception.Message
    Write-Host "If the port is already in use, another server (or the Node version) may still be running on $Port."
}
