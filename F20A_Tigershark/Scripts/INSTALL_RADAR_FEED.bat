@echo off
rem Manual installer for the F-20A APG-67 radar world feed (only needed if the automatic install did not run).
set "SG=%USERPROFILE%\Saved Games\DCS\Scripts"
if not exist "%SG%" mkdir "%SG%"
copy /Y "%~dp0F20A_RadarExport.lua" "%SG%\F20A_RadarExport.lua" >nul
findstr /C:"F20A_RadarExport.lua" "%SG%\Export.lua" >nul 2>&1 || (
  echo.>> "%SG%\Export.lua"
  echo -- F-20A Tigershark APG-67 radar world feed>> "%SG%\Export.lua"
  echo pcall^(function^(^) dofile^(lfs.writedir^(^) .. [[Scripts\F20A_RadarExport.lua]]^) end^)>> "%SG%\Export.lua"
)
echo F-20A radar feed installed to "%SG%".
pause
