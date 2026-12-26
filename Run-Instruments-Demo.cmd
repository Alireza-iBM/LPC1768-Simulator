@echo off
setlocal
cd /d "%~dp0app"
set "LPC_BACKEND_DIR=%~dp0backend"
set "LPC_LAB_PORT=18798"
start "" "build\lab96\Lab96.exe"
