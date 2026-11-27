@echo off
rem Запуск графического установщика Aristocrat USB.
rem Права администратора запросятся автоматически.
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0AristocratUSB.ps1"
