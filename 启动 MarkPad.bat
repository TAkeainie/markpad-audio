@echo off
rem Fallback launcher (use this only if the .vbs is blocked).
rem Same local server, but a minimized console window stays open; closing it stops the server.
powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File "%~dp0serve.ps1"
