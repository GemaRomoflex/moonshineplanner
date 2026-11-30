@echo off
setlocal enabledelayedexpansion
title Moonshine Flow Manager - Axiom 24/7 Launcher
color 0B

cd /d "%~dp0"

echo ====================================================================
echo    MOONSHINE FLOW MANAGER ^| AXIOM MANUFACTURING 24/7
echo    Control de Pedidos, Secuenciacion y Escaner de Outlook
echo ====================================================================
echo.

:: 1. Verificacion de integridad de archivos
if not exist "%~dp0index.html" (
    color 0C
    echo [ERROR CRITICO] No se encontro el archivo "index.html" en esta carpeta.
    echo Ruta actual: "%~dp0"
    echo.
    echo --------------------------------------------------------------------
    echo  CAUSA DEL PROBLEMA:
    echo  Parece que se copio unicamente el archivo .bat a esta computadora.
    echo.
    echo  SOLUCION:
    echo  Para ejecutar Moonshine en otra computadora, debes copiar la
    echo  CARPETA COMPLETA (incluyendo index.html, app.js, server.ps1, etc.)
    echo  o extraer todos los archivos del archivo comprimido (.zip).
    echo --------------------------------------------------------------------
    echo.
    pause
    exit /b 1
)

:: 2. Verificar si el servidor ya esta activo y respondiendo en 8080 u 8081
set "ACTIVE_PORT="
for %%P in (8080 8081 8082 8085) do (
    powershell -NoProfile -Command "$ErrorActionPreference='SilentlyContinue'; $r = (Invoke-WebRequest -Uri 'http://localhost:%%P/api/network-info' -UseBasicParsing -TimeoutSec 1); if ($r.StatusCode -eq 200) { exit 0 } else { exit 1 }" >nul 2>&1
    if !ERRORLEVEL! EQU 0 (
        set "ACTIVE_PORT=%%P"
        goto :already_running
    )
)
goto :start_server

:already_running
echo [OK] El servidor Moonshine ya esta activo en http://localhost:%ACTIVE_PORT%.
echo Abriendo la aplicacion en tu navegador...
start "" "http://localhost:%ACTIVE_PORT%"
timeout /t 2 >nul
exit /b 0

:start_server
:: 3. Verificar si existe server.ps1 para iniciar el backend
if not exist "%~dp0server.ps1" (
    echo [AVISO] No se encontro "server.ps1".
    echo Abriendo Moonshine en modo directo (sin servidor de Outlook)...
    start "" "%~dp0index.html"
    timeout /t 3 >nul
    exit /b 0
)

echo [INFO] Iniciando Servidor Local con conexion a Outlook...
echo [INFO] Se abrira una ventana de consola con el servidor.
echo.

:: Intentar iniciar con PowerShell (con bypass de ejecucion y cambio de directorio seguro)
start "Moonshine Server 8080" powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Set-Location -LiteralPath '%~dp0'; if (Test-Path '.\server.ps1') { & '.\server.ps1' } else { Write-Host 'server.ps1 no encontrado' -ForegroundColor Red; Read-Host 'Presiona Enter' }"

:: Esperar hasta 4 segundos a que el servidor levante probando los puertos
echo [INFO] Esperando inicio del servidor...
set "SERVER_UP=0"
for /L %%i in (1,1,4) do (
    timeout /t 1 >nul
    for %%P in (8080 8081 8082 8085) do (
        powershell -NoProfile -Command "$ErrorActionPreference='SilentlyContinue'; $r = (Invoke-WebRequest -Uri 'http://localhost:%%P/api/network-info' -UseBasicParsing -TimeoutSec 1); if ($r.StatusCode -eq 200) { exit 0 } else { exit 1 }" >nul 2>&1
        if !ERRORLEVEL! EQU 0 (
            set "ACTIVE_PORT=%%P"
            set "SERVER_UP=1"
            goto :server_ready
        )
    )
)

:server_ready
if "%SERVER_UP%"=="1" (
    echo [OK] Servidor iniciado correctamente en http://localhost:%ACTIVE_PORT%.
    echo Abriendo navegador...
    start "" "http://localhost:%ACTIVE_PORT%"
) else (
    echo.
    echo [AVISO] El servidor HTTP demoro en responder o PowerShell esta restringido.
    echo Abriendo la aplicacion directamente en tu navegador por seguridad...
    start "" "%~dp0index.html"
)

timeout /t 2 >nul
exit /b 0
