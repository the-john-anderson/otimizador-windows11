@echo off
rem Executa a otimizacao com duplo clique (o script pede elevacao via UAC sozinho)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Invoke-Win11CeleronStudy.ps1"
if errorlevel 1 (
    echo.
    echo Ocorreu um erro ao iniciar o script (codigo %errorlevel%).
    pause
)
