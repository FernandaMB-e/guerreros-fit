
@echo off

setlocal

set "DATA_DIR=%LOCALAPPDATA%\GuerrerosFit"
set "STOP_FILE=%DATA_DIR%\stop.flag"

if not exist "%DATA_DIR%" (
    echo Guerreros Fit no esta ejecutandose.
    exit /b 1
)

> "%STOP_FILE%" echo stop

echo Se ha solicitado cerrar Guerreros Fit.
echo El servidor se detendra correctamente.

endlocal
exit /b 0
