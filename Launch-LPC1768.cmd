@echo off
setlocal
cd /d "%~dp0app"
set "LPC_BACKEND_DIR=%~dp0backend"
if not defined LPC_LAB_PORT set "LPC_LAB_PORT=18778"
if not defined LPC_PYTHON if exist "%LPC_BACKEND_DIR%\.venv\Scripts\python.exe" set "LPC_PYTHON=%LPC_BACKEND_DIR%\.venv\Scripts\python.exe"
set "LPC_APP=build\windows\x64\runner\Release\flutter_application_embeddedsystems.exe"
if exist "%LPC_APP%" (
  start "" "%LPC_APP%"
) else (
  start "" "build\desktop\LPC1768.exe"
)
