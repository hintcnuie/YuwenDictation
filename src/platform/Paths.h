#pragma once

#include <filesystem>
#include <string>

namespace ywd::platform {

// Per-user application data directory:
//   Windows: %APPDATA%/YuwenDictation
//   macOS:   ~/Library/Application Support/YuwenDictation
//   Linux:   $XDG_DATA_HOME/YuwenDictation or ~/.local/share/YuwenDictation
// The directory is created on demand. Tests may call setAppSupportRoot() to use
// a temporary directory instead.
std::filesystem::path appSupportDirectory();

// Overrides the per-user base directory (the parent of YuwenDictation). Pass an
// empty path to restore the platform default. Used by the UI smoke test.
void setAppSupportRoot(const std::filesystem::path& root);

std::filesystem::path ensureDirectory(const std::filesystem::path& path);
std::filesystem::path supportSubdirectory(const std::string& name);

// Resource lookup mirrors the macOS AppPaths behavior:
//   1. YWD_DATA_DIR when set (data only)
//   2. bundled root (macOS: <exe>/../Resources, Windows: <exe>/resources)
//   3. the source tree (YWD_SOURCE_DIR) for dev/self-test runs
std::filesystem::path resourceRoot(const std::string& bundledSubdirectory = "resources");
std::filesystem::path dataDirectory(const std::string& bundledSubdirectory = "resources");
std::filesystem::path assetsDirectory(const std::string& bundledSubdirectory = "resources");
std::filesystem::path imagesDirectory(const std::string& bundledSubdirectory = "resources");
std::filesystem::path scriptsDirectory(const std::string& bundledSubdirectory = "resources");

std::filesystem::path executableDirectory();

// Converts a UTF-8 string to a native filesystem path (needed for the Chinese
// data file names on Windows, where the narrow code page is not UTF-8).
std::filesystem::path utf8Path(const std::string& utf8);

// Compile-time source directory fallback (YWD_SOURCE_DIR or ".").
std::string sourceDirectory();

}  // namespace ywd::platform
