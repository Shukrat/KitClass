@echo off
rem Links each kit's Libs\KitClass folder to this KitClass folder (a directory
rem junction, no admin rights needed), so every class kit loads this one copy.
rem Run it once from the KitClass folder that sits next to the kit folders.
rem Any folder next to this one whose .toc loads KitClass.xml is linked, so a
rem new kit needs no change here.
setlocal
set "CLS=%~dp0"
set "CLS=%CLS:~0,-1%"
set "FOUND="
for /d %%K in ("%CLS%\..\*") do call :link "%%~fK" "%%~nxK"
if not defined FOUND echo No kits next to KitClass load it.
pause
exit /b

:link
if /i "%~2"=="KitClass" exit /b
findstr /m /i /l /c:"KitClass.xml" "%~1\*.toc" >nul 2>&1 || exit /b
set "FOUND=1"
if not exist "%~1\Libs\" mkdir "%~1\Libs"
if exist "%~1\Libs\KitClass\" (
  echo %~2: already linked
) else (
  mklink /J "%~1\Libs\KitClass" "%CLS%"
)
exit /b
