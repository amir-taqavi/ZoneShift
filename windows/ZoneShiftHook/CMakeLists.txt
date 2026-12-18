cmake_minimum_required(VERSION 3.20)
project(ZoneShiftHook LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Statically link the MSVC runtime so users don't need VC++ Redistributable
if(MSVC)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
endif()

include(FetchContent)
FetchContent_Declare(
    minhook
    GIT_REPOSITORY https://github.com/TsudaKageyu/minhook.git
    GIT_TAG v1.3.3
)
FetchContent_MakeAvailable(minhook)

add_library(ZoneShiftHook SHARED
    src/hook_main.cpp
)

target_link_libraries(ZoneShiftHook PRIVATE minhook advapi32)
target_compile_definitions(ZoneShiftHook PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)

# Standalone verification executable used in CI to verify real Win32 timezone injection
add_executable(tz_verify
    tests/tz_verify.cpp
)
target_link_libraries(tz_verify PRIVATE advapi32)
target_compile_definitions(tz_verify PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)

# Lightweight injector CLI for CI testing
add_executable(tz_inject_test
    tests/tz_inject_test.cpp
)
target_compile_definitions(tz_inject_test PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
