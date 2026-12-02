cmake_minimum_required(VERSION 3.20)
project(F20A_EFM CXX)
set(CMAKE_CXX_STANDARD 17)
set(DCS_ROOT "C:/Program Files (x86)/Steam/steamapps/common/DCSWorld" CACHE PATH "DCS World install root")
add_library(F20A_EFM SHARED src/F20A_EFM.cpp)
target_include_directories(F20A_EFM PRIVATE "${DCS_ROOT}/API/include")
set_property(TARGET F20A_EFM PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded")  # static CRT, no redist needed
target_compile_options(F20A_EFM PRIVATE /W3 /O2 /fp:fast)
set_target_properties(F20A_EFM PROPERTIES
  RUNTIME_OUTPUT_DIRECTORY_RELEASE "${CMAKE_CURRENT_SOURCE_DIR}/../bin"
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/../bin")

# Offline performance check (not shipped): build/Release/perf_check.exe
add_executable(perf_check test/perf_check.cpp)
target_include_directories(perf_check PRIVATE "${DCS_ROOT}/API/include")
set_property(TARGET perf_check PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded")
add_executable(dyn_check test/dyn_check.cpp)
target_include_directories(dyn_check PRIVATE "${DCS_ROOT}/API/include")
set_property(TARGET dyn_check PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded")
add_executable(plot_data test/plot_data.cpp)
target_include_directories(plot_data PRIVATE "${DCS_ROOT}/API/include")
set_property(TARGET plot_data PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded")
