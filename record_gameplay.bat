@echo off
setlocal

set "GODOT=D:\Godot\Godot_v4.7.2-stable_win64_console.exe"
set "PROJECT=d:\UIT\NamBonUIT\primalps1\demo_godot"
set "OUT_DIR=d:\UIT\NamBonUIT\primalps1\renders"

if not exist "%OUT_DIR%" mkdir "%OUT_DIR%"

for /f "delims=" %%I in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss"') do set "TS=%%I"
set "OUT_FILE=%OUT_DIR%\my_gameplay_%TS%.avi"

echo ========================================================================
echo   PRIMAL SLACKER - GODOT MOVIE MAKER RECORDER (1280x720 @ 30 FPS)
echo ========================================================================
echo   File se luu tai:
echo     %OUT_FILE%
echo.
echo   Dang khoi dong game... (doi 3-5 giay de cua so game hien len)
echo   Phim tat huu ich:
echo     G = Dich chuyen toi cong Hang Bang
echo     N = Doi gio Sang / Trua / Chieu / Dem
echo     1/2/3/4 = Dao / Lao / Da / Duoc lua
echo     F = Am sat - Chuot phai va trai = Ngam va Nem
echo     Dong cua so game (hoac Quit) de ket thuc va luu video!
echo ========================================================================
echo.

"%GODOT%" --path "%PROJECT%" --resolution 1280x720 --fixed-fps 30 --write-movie "%OUT_FILE%"

echo.
if exist "%OUT_FILE%" (
    echo DA LUU VIDEO THANH CONG: %OUT_FILE%
) else (
    echo [CANH BAO] Khong tim thay file video xuat ra.
)
echo.
pause