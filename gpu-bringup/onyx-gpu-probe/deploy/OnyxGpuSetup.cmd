@echo off
rem One-shot startup launcher (no keyboard needed). Removes itself before launching.
del /f /q "%~f0" >nul 2>nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\OnyxGpuProbe\onyx-autorun.ps1"
