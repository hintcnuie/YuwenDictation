cmake_minimum_required(VERSION 3.25)

# The portable core is C++20; Objective-C++/AppKit is enabled only on Apple
# platforms. Windows CI builds the core and core_tests first (YWD_CORE_ONLY).
project(YuwenDictation VERSION 0.2.0 LANGUAGES CXX)
if(APPLE)
    set(CMAKE_OBJCXX_STANDARD 20)
    set(CMAKE_OBJCXX_STANDARD_REQUIRED ON)
    enable_language(OBJCXX)
    set(CMAKE_OSX_DEPLOYMENT_TARGET "13.0" CACHE STRING "Minimum macOS version")
endif()

option(YWD_CORE_ONLY "Build only the portable core and core_tests" OFF)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

set(YWD_CORE_SOURCES
    src/core/MatchEngine.cpp
    src/core/ScoreRules.cpp
    src/core/Leitner.cpp
    src/core/DateUtil.cpp
    src/core/BriefingCode.cpp
)

add_library(ywd_core STATIC ${YWD_CORE_SOURCES})
target_include_directories(ywd_core PUBLIC
    ${CMAKE_SOURCE_DIR}/src
    ${CMAKE_SOURCE_DIR}/src/core
)
target_compile_options(ywd_core PRIVATE
    $<$<CXX_COMPILER_ID:MSVC>:/W4>
    $<$<NOT:$<CXX_COMPILER_ID:MSVC>>:-Wall -Wextra -Wpedantic>
)

# Pure C++ unit tests: available on macOS, Windows, and Linux.
add_executable(core_tests tests/core_tests.cpp)
target_link_libraries(core_tests PRIVATE ywd_core)

enable_testing()
add_test(NAME core_tests COMMAND core_tests)

if(APPLE AND NOT YWD_CORE_ONLY)
    set(YWD_SERVICE_SOURCES
        src/data/WordBookLoader.mm
        src/services/AppPaths.mm
        src/services/ProgressStore.mm
        src/services/SettingsStore.mm
        src/services/TtsService.mm
        src/services/CameraService.mm
        src/services/AudioService.mm
        src/services/VisionOcrService.mm
        src/services/PdfSheetService.mm
        src/services/PinyinService.mm
        src/services/PhotoService.mm
    )

    set(YWD_FRAMEWORKS
        "-framework Cocoa"
        "-framework AVFoundation"
        "-framework Vision"
        "-framework ImageIO"
        "-framework CoreGraphics"
        "-framework CoreText"
        "-framework QuartzCore"
    )

    # Self-test / headless verification target.
    add_executable(ywd_self_test
        tests/self_test_main.mm
        src/SelfTest.mm
        ${YWD_SERVICE_SOURCES}
    )
    target_include_directories(ywd_self_test PRIVATE
        ${CMAKE_SOURCE_DIR}/src
        ${CMAKE_SOURCE_DIR}/src/core
        ${CMAKE_SOURCE_DIR}/src/data
        ${CMAKE_SOURCE_DIR}/src/services
    )
    target_compile_definitions(ywd_self_test PRIVATE
        YWD_SOURCE_DIR="${CMAKE_SOURCE_DIR}"
    )
    target_compile_options(ywd_self_test PRIVATE
        $<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>
        $<$<COMPILE_LANGUAGE:CXX>:-Wall -Wextra>
    )
    target_link_libraries(ywd_self_test PRIVATE ywd_core ${YWD_FRAMEWORKS})

    add_test(NAME self_test COMMAND ywd_self_test)
    set_tests_properties(self_test PROPERTIES
        WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
    )

    # macOS application bundle (MVP-1).
    set(YWD_APP_SOURCES
        src/main.mm
        src/AppDelegate.mm
        src/ui/MainViewController.mm
        src/ui/MascotButton.mm
        src/SelfTest.mm
        ${YWD_SERVICE_SOURCES}
    )

    add_executable(yuwen_dictation MACOSX_BUNDLE ${YWD_APP_SOURCES})
    target_include_directories(yuwen_dictation PRIVATE
        ${CMAKE_SOURCE_DIR}/src
        ${CMAKE_SOURCE_DIR}/src/core
        ${CMAKE_SOURCE_DIR}/src/data
        ${CMAKE_SOURCE_DIR}/src/services
        ${CMAKE_SOURCE_DIR}/src/ui
    )
    target_compile_definitions(yuwen_dictation PRIVATE
        YWD_SOURCE_DIR="${CMAKE_SOURCE_DIR}"
    )
    target_compile_options(yuwen_dictation PRIVATE
        $<$<COMPILE_LANGUAGE:OBJCXX>:-fobjc-arc>
        $<$<COMPILE_LANGUAGE:CXX>:-Wall -Wextra>
    )
    target_link_libraries(yuwen_dictation PRIVATE
        ywd_core
        ${YWD_FRAMEWORKS}
        "-framework UniformTypeIdentifiers"
    )
    set_target_properties(yuwen_dictation PROPERTIES
        MACOSX_BUNDLE_INFO_PLIST "${CMAKE_SOURCE_DIR}/resources/Info.plist"
        MACOSX_BUNDLE_BUNDLE_NAME "YuwenDictation"
        MACOSX_BUNDLE_GUI_IDENTIFIER "com.hintcnuie.yuwendictation"
        MACOSX_BUNDLE_SHORT_VERSION_STRING "0.2.0"
        MACOSX_BUNDLE_BUNDLE_VERSION "1"
    )
    add_custom_command(TARGET yuwen_dictation POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E make_directory
                "$<TARGET_FILE_DIR:yuwen_dictation>/../Resources"
        COMMAND ${CMAKE_COMMAND} -E copy_directory
                "${CMAKE_SOURCE_DIR}/data"
                "$<TARGET_FILE_DIR:yuwen_dictation>/../Resources/data"
        COMMAND ${CMAKE_COMMAND} -E copy_directory
                "${CMAKE_SOURCE_DIR}/assets"
                "$<TARGET_FILE_DIR:yuwen_dictation>/../Resources/assets"
        COMMAND ${CMAKE_COMMAND} -E copy_directory
                "${CMAKE_SOURCE_DIR}/images"
                "$<TARGET_FILE_DIR:yuwen_dictation>/../Resources/images"
        COMMAND ${CMAKE_COMMAND} -E copy_directory
                "${CMAKE_SOURCE_DIR}/scripts"
                "$<TARGET_FILE_DIR:yuwen_dictation>/../Resources/scripts"
    )
endif()
