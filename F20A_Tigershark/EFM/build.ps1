# Builds bin\F20A_EFM.dll (x64, Release). Requires Visual Studio C++ workload + CMake.
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
cmake -S $here -B "$here\build" -A x64
cmake --build "$here\build" --config Release
Write-Host "Built: $(Resolve-Path "$here\..\bin\F20A_EFM.dll")"
