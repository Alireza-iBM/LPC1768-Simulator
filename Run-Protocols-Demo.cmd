@echo off
setlocal
cd /d "%~dp0app"
set "LPC_BACKEND_DIR=%~dp0backend"
set "LPC_LAB_PORT=18801"
start "" "build\lab99\Lab99.exe"
