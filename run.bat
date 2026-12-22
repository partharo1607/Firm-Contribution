@echo off
REM Candidate Filter Agent - start on Windows (double-click or run from VS Code terminal)
REM Optional: set PORT=8080 before running to use another port.
setlocal
cd /d "%~dp0"
if "%PORT%"=="" set "PORT=8000"
set "PYTHONUTF8=1"
set "VENV_PY=.venv\Scripts\python.exe"

REM A .venv copied from macOS/Linux (bin\ instead of Scripts\) or one whose Python was uninstalled can't be used
if exist .venv (
    "%VENV_PY%" -c "import sys" >nul 2>nul || (
        echo Removing a virtual environment that doesn't work on this machine...
        rmdir /s /q .venv
    )
)

if exist "%VENV_PY%" goto :packages
call :find_python
if not defined PY (
    echo.
    echo Python 3.10 or newer is required. Install it from https://www.python.org/downloads/
    echo and tick "Add python.exe to PATH" during setup, then run this again.
    pause
    exit /b 1
)
echo Creating virtual environment...
%PY% -m venv .venv || (echo Could not create the virtual environment. & pause & exit /b 1)

:packages

echo Checking packages...
"%VENV_PY%" -m pip install -q --disable-pip-version-check -r requirements.txt || (
    echo Package install failed - check your internet connection or proxy, then run this again.
    pause
    exit /b 1
)

if not exist .env (
    copy .env.example .env >nul
    echo.
    echo A .env file was created. Fill in your Azure OpenAI details, save it, then run this again.
    notepad .env
    exit /b 0
)

REM Port already taken (usually an earlier copy of this app that is still running)
for /f "tokens=5" %%p in ('netstat -ano -p tcp ^| findstr /r /c:":%PORT% .*LISTENING"') do (
    echo.
    echo Port %PORT% is already in use by process %%p.
    choice /c YN /m "Stop that process and continue"
    if errorlevel 2 (echo Close the other server, or run: set PORT=8080 ^& run.bat & pause & exit /b 1)
    taskkill /PID %%p /F >nul
    timeout /t 1 /nobreak >nul
    goto :start
)

:start
echo.
echo Starting at http://localhost:%PORT%   (Ctrl+C to stop)
REM Open the browser once the server has had a few seconds to start
start "" /b powershell -NoProfile -WindowStyle Hidden -Command "Start-Sleep 4; Start-Process 'http://localhost:%PORT%'"
"%VENV_PY%" -m uvicorn backend.main:app --host 127.0.0.1 --port %PORT%
pause
exit /b 0

:find_python
REM Prefer the py launcher; "python" alone may be the Microsoft Store placeholder
set "PY="
py -3 -c "import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)" >nul 2>nul && set "PY=py -3" && exit /b 0
python -c "import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)" >nul 2>nul && set "PY=python" && exit /b 0
exit /b 1
