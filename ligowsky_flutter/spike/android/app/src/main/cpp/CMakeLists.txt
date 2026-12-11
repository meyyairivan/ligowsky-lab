cmake_minimum_required(VERSION 3.22.1)
project(cn_capture C)

add_library(cn_capture SHARED capture.c)
target_compile_options(cn_capture PRIVATE -O2 -fvisibility=hidden)
target_link_libraries(cn_capture log m)
# 16 KB page size (Android 15+ devices)
target_link_options(cn_capture PRIVATE "-Wl,-z,max-page-size=16384")
