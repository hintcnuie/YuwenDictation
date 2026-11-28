cmake_minimum_required(VERSION 3.25)

project(YuwenDictation VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

add_executable(yuwen_dictation
    src/main.cpp
)

target_compile_options(yuwen_dictation PRIVATE
    $<$<CXX_COMPILER_ID:MSVC>:/W4>
    $<$<NOT:$<CXX_COMPILER_ID:MSVC>>:-Wall -Wextra -Wpedantic>
)

# Qt / OpenCV / llama.cpp 将在 Sprint 0 的后续任务中以可选依赖接入。
# 保持当前最小骨架可在无第三方依赖时构建，便于 CLion 首次打开。
