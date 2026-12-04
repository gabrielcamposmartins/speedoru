@echo off
rem Liga o servidor de voz dos engenheiros (Qwen3-TTS na GPU local, http://127.0.0.1:8766).
rem Precisa de um Python com torch (CUDA) e qwen-tts==0.1.1: por padrao, o .venv do
rem assets-pipeline\local-server (o mesmo do servidor de modelos), ou o de SPEEDORU_VOICE_PYTHON.
rem Modelos: SPEEDORU_QWEN3_TTS (padrao D:\modelos\qwen3-tts), com as pastas
rem Qwen3-TTS-12Hz-1.7B-CustomVoice e Qwen3-TTS-12Hz-1.7B-Base.
rem Verificador de timbre: ECAPA, se o speechbrain estiver instalado nesse Python
rem (pip install speechbrain); senao, WavLM-SV.
rem Feche esta janela para desligar o servidor.
chcp 65001 >nul
title Speedoru - Servidor de voz dos engenheiros
cd /d "%~dp0.."

set "PY=%SPEEDORU_VOICE_PYTHON%"
if "%PY%"=="" set "PY=%~dp0..\..\assets-pipeline\local-server\.venv\Scripts\python.exe"
if not exist "%PY%" (
    echo Nao achei o Python com torch e qwen-tts em: %PY%
    echo Rode o setup do assets-pipeline ^(local-server\setup.ps1^) ou defina SPEEDORU_VOICE_PYTHON.
    pause
    exit /b 1
)
"%PY%" tools\engineer_voice_server.py %*
if errorlevel 1 pause
