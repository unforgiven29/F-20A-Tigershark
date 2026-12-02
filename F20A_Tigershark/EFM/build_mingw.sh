#!/usr/bin/env bash
# Cross-build bin/F20A_EFM.dll on Linux with MinGW-w64 (alternative to build.ps1 / MSVC).
# Usage: EFM/build_mingw.sh <path to DCS SDK include dir containing FM/wHumanCustomPhysicsAPI*.h>
#   e.g. "<DCS>/API/include" copied from a DCS install. The header must be the newer
#   version that declares ed_fm_set_draw_args_v2 (otherwise animations do not export).
set -euo pipefail
INC="${1:?usage: build_mingw.sh <DCS API include dir>}"
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/FM"; cp "$INC"/FM/*.h "$TMP/FM/"
# The SDK uses a Windows-style #include "FM\wHumanCustomPhysicsAPI.h"
cp "$TMP/FM/wHumanCustomPhysicsAPI.h" "$TMP/FM\\wHumanCustomPhysicsAPI.h"
x86_64-w64-mingw32-g++-posix -std=c++17 -O2 -shared -static -static-libgcc -static-libstdc++ \
    -Wall -Wno-unused -I"$TMP" -I"$TMP/FM" "$HERE/src/F20A_EFM.cpp" -o "$HERE/../bin/F20A_EFM.dll"
x86_64-w64-mingw32-strip "$HERE/../bin/F20A_EFM.dll"
n=$(x86_64-w64-mingw32-objdump -p "$HERE/../bin/F20A_EFM.dll" | grep -c ' ed_fm_' || true)
echo "built bin/F20A_EFM.dll ($n ed_fm_ exports; expect 40)"
