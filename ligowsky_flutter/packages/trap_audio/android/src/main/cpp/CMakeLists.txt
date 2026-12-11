cmake_minimum_required(VERSION 3.22.1)
project(trap_audio C)

# libtrap_audio.so: miniaudio (vendored, docs/android/packages.md) and the ring buffer. Capture only.
add_library(trap_audio SHARED capture.c)
target_compile_options(trap_audio PRIVATE -O2 -fvisibility=hidden)
target_link_libraries(trap_audio log m)
# 16 KB page size (Android 15+ devices)
target_link_options(trap_audio PRIVATE "-Wl,-z,max-page-size=16384")
