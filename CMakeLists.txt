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
if(WIN32)
    # Needed for resources/app.rc.in (exe icon) with Ninja/VS generators.
    enable_language(RC)
endif()

option(YWD_CORE_ONLY "Build only the portable core and core_tests" OFF)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# The data model, tests, and UI contain Chinese UTF-8 literals. Without this,
# MSVC interprets source files in the system code page.
if(MSVC)
    add_compile_options(/utf-8)
endif()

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

# Portable data/settings/progress layer shared by the Windows/Qt UI and tests.
# It avoids Foundation and Qt so the Windows core CI keeps covering it.
set(YWD_PLATFORM_SOURCES
    src/platform/Json.cpp
    src/platform/Paths.cpp
    src/platform/BookRepository.cpp
    src/platform/SettingsRepository.cpp
    src/platform/ProgressRepository.cpp
    src/platform/CacheKeys.cpp
)

add_library(ywd_platform STATIC ${YWD_PLATFORM_SOURCES})
target_include_directories(ywd_platform PUBLIC
    ${CMAKE_SOURCE_DIR}/src
    ${CMAKE_SOURCE_DIR}/src/core
    ${CMAKE_SOURCE_DIR}/src/platform
)
target_link_libraries(ywd_platform PUBLIC ywd_core)
target_compile_definitions(ywd_platform PRIVATE
    YWD_SOURCE_DIR="${CMAKE_SOURCE_DIR}"
)
target_compile_options(ywd_platform PRIVATE
    $<$<CXX_COMPILER_ID:MSVC>:/W4>
    $<$<NOT:$<CXX_COMPILER_ID:MSVC>>:-Wall -Wextra -Wpedantic>
)

# Pure C++ unit tests: available on macOS, Windows, and Linux.
add_executable(core_tests tests/core_tests.cpp)
target_link_libraries(core_tests PRIVATE ywd_core)

add_executable(platform_tests tests/platform_tests.cpp)
target_link_libraries(platform_tests PRIVATE ywd_platform)
target_compile_definitions(platform_tests PRIVATE
    YWD_SOURCE_DIR="${CMAKE_SOURCE_DIR}"
)

enable_testing()
add_test(NAME core_tests COMMAND core_tests)
add_test(NAME platform_tests COMMAND platform_tests)

# Windows Qt 6 desktop UI (Epic #68 / Story #80). Enabled explicitly with
# -DYWD_QT_UI=ON so existing macOS/CI builds stay Qt-free by default.
option(YWD_QT_UI "Build the Qt 6 desktop UI (Windows/macOS)" OFF)
if(YWD_QT_UI)
    find_package(Qt6 6.5 REQUIRED COMPONENTS
        Core Gui Widgets Network Multimedia Concurrent)

    set(YWD_QT_SOURCES
        src/qt/main.cpp
        src/qt/AppTheme.cpp
        src/qt/Widgets.cpp
        src/qt/SpeechService.cpp
        src/qt/AudioService.cpp
        src/qt/Pages.cpp
        src/qt/MainWindow.cpp
    )

    qt_add_executable(yuwen_dictation_qt ${YWD_QT_SOURCES})
    set_target_properties(yuwen_dictation_qt PROPERTIES AUTOMOC ON)
    if(WIN32)
        # GUI subsystem: no console window when launched from Explorer.
        # Qt6::Core pulls in the Windows entry point for WIN32_EXECUTABLE
        # targets; keep Debug logs in the debugger, CTest uses exit codes.
        set_target_properties(yuwen_dictation_qt PROPERTIES
            WIN32_EXECUTABLE TRUE
        )
        # Explorer/taskbar icon for the .exe itself (the window icon is set
        # from images/logo.png at runtime). The RC file is generated so the
        # icon path is absolute; rc.exe runs from the build directory.
        set(YWD_QT_ICON "${CMAKE_SOURCE_DIR}/resources/app.ico")
        configure_file(
            "${CMAKE_SOURCE_DIR}/resources/app.rc.in"
            "${CMAKE_CURRENT_BINARY_DIR}/ywd_app.rc"
            @ONLY
        )
        target_sources(yuwen_dictation_qt PRIVATE
            "${CMAKE_CURRENT_BINARY_DIR}/ywd_app.rc")
    endif()
    target_include_directories(yuwen_dictation_qt PRIVATE
        ${CMAKE_SOURCE_DIR}/src
        ${CMAKE_SOURCE_DIR}/src/core
        ${CMAKE_SOURCE_DIR}/src/platform
        ${CMAKE_SOURCE_DIR}/src/qt
    )
    target_compile_definitions(yuwen_dictation_qt PRIVATE
        YWD_SOURCE_DIR="${CMAKE_SOURCE_DIR}"
    )
    target_compile_options(yuwen_dictation_qt PRIVATE
        $<$<CXX_COMPILER_ID:MSVC>:/W4>
        $<$<NOT:$<CXX_COMPILER_ID:MSVC>>:-Wall -Wextra>
    )
    target_link_libraries(yuwen_dictation_qt PRIVATE
        ywd_platform
        Qt6::Widgets
        Qt6::Network
        Qt6::Multimedia
        Qt6::Concurrent
    )

    # Self-contained dev run: platform::resourceRoot() checks <exe>/resources
    # before falling back to YWD_SOURCE_DIR, so both the build tree and the
    # installed package can locate data/assets/images without Qt Creator.
    add_custom_command(TARGET yuwen_dictation_qt POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E make_directory
                "$<TARGET_FILE_DIR:yuwen_dictation_qt>/resources"
        COMMAND ${CMAKE_COMMAND} -E copy_directory
                "${CMAKE_SOURCE_DIR}/data"
                "$<TARGET_FILE_DIR:yuwen_dictation_qt>/resources/data"
        COMMAND ${CMAKE_COMMAND} -E copy_directory
                "${CMAKE_SOURCE_DIR}/assets"
                "$<TARGET_FILE_DIR:yuwen_dictation_qt>/resources/assets"
        COMMAND ${CMAKE_COMMAND} -E copy_directory
                "${CMAKE_SOURCE_DIR}/images"
                "$<TARGET_FILE_DIR:yuwen_dictation_qt>/resources/images"
    )

    # `cmake --install` produces the folder that windeployqt/Qt plugins are
    # added to when packaging for Windows.
    install(TARGETS yuwen_dictation_qt
        RUNTIME DESTINATION .
        BUNDLE DESTINATION .
    )
    install(DIRECTORY data assets images DESTINATION resources)

    add_test(NAME qt_ui_smoke COMMAND yuwen_dictation_qt --ui-smoke)
    set_tests_properties(qt_ui_smoke PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen"
        WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
    )
endif()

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
