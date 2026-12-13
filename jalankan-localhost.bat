@echo off
title GTG Hub - localhost:8080
cd /d "%~dp0"
echo GTG Hub berjalan di http://localhost:8080
echo Tutup jendela ini atau tekan Ctrl+C untuk berhenti.
start "" http://localhost:8080
node server-localhost.js
pause
