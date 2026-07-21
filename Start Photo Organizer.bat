@echo off
rem AI Photo Organizer - double-click launcher
cd /d "%~dp0"

where python >nul 2>nul
if %errorlevel%==0 (
    python server.py
) else (
    where py >nul 2>nul
    if %errorlevel%==0 (
        py -3 server.py
    ) else (
        echo.
        echo Could not find Python. Please install Python 3 and try again.
        pause
        exit /b 1
    )
)

if errorlevel 1 (
    echo.
    echo Photo Organizer stopped with an error. See the message above.
    pause
)
