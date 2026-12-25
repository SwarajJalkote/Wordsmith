cmake_minimum_required(VERSION 3.22.1)
project(wtw_jni C)

add_library(wtw_ffi SHARED IMPORTED)
set_target_properties(
    wtw_ffi PROPERTIES
    IMPORTED_LOCATION "${CMAKE_CURRENT_SOURCE_DIR}/../jniLibs/${ANDROID_ABI}/libwtw_ffi.so"
)

add_library(wtw_jni SHARED wtw_jni.c)
target_include_directories(wtw_jni PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(wtw_jni wtw_ffi log)
