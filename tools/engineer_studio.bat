@echo off
rem Abre o Estudio de engenheiros do Speedoru (pagina local em http://127.0.0.1:8770).
rem Feche esta janela para desligar o estudio; as tarefas em andamento param junto.
chcp 65001 >nul
title Speedoru - Estudio de engenheiros
cd /d "%~dp0.."

where python >nul 2>nul
if %errorlevel%==0 (
    python tools\engineer_studio.py %*
    goto fim
)
where py >nul 2>nul
if %errorlevel%==0 (
    py -3 tools\engineer_studio.py %*
    goto fim
)
echo Python nao foi encontrado. Instale em https://www.python.org/downloads/ e marque "Add python.exe to PATH".
pause
exit /b 1

:fim
if errorlevel 1 pause
