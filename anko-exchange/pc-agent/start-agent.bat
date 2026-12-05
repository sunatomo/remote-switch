@echo off
cd /d "%~dp0"
echo Starting anko PC agent on http://127.0.0.1:9878/
echo View page: http://127.0.0.1:9878/view
echo Close this window to stop the agent.
powershell -ExecutionPolicy Bypass -File "%~dp0agent.ps1"
pause
