@echo off

cd /d "%~dp0\..\.."

powershell -NoProfile -ExecutionPolicy Bypass -File "scripts\windows\build-installer.ps1"

if errorlevel 1 (
    echo.
    echo No se pudo completar la compilacion.
) else (
    echo.
    echo Instalador generado correctamente.
    echo dist\installer\GuerrerosFit-Setup.exe
)

pause