@echo off
title Primal PS1 - Caveman Character Demo
set "GODOT_EXE=D:\Godot\Godot_v4.7.2-stable_win64.exe"
set "PROJECT_DIR=%~dp0demo_godot"

if not exist "%GODOT_EXE%" (
    echo [LOI] Khong tim thay Godot tai: %GODOT_EXE%
    pause
    exit /b 1
)

echo ========================================================
echo   PRIMAL PS1 - DANG MO DEMO DIEU KHIEN NHAN VAT...
echo   (Lan dau mo co the mat ~5-10 giay de import assets)
echo ========================================================

"%GODOT_EXE%" --path "%PROJECT_DIR%"
