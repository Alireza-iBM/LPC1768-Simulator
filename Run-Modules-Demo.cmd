@echo off
setlocal
cd /d "%~dp0app"
set "LPC_BACKEND_DIR=%~dp0backend"
set "LPC_LAB_PORT=18794"
start "" "build\lab93\Lab93.exe"
