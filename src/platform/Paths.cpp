#include "Paths.h"

#include <cstdlib>

#ifdef _WIN32
#include <windows.h>
#elif defined(__APPLE__)
#include <mach-o/dyld.h>
#endif

namespace ywd::platform {
namespace {

std::filesystem::path gSupportRoot;

std::filesystem::path homeDirectory() {
#ifdef _WIN32
    if (const wchar_t* home = _wgetenv(L"USERPROFILE")) return home;
    const wchar_t* drive = _wgetenv(L"HOMEDRIVE");
    const wchar_t* path = _wgetenv(L"HOMEPATH");
    if (drive && path) return std::filesystem::path(std::wstring(drive) + path);
#else
    if (const char* home = std::getenv("HOME")) return home;
#endif
    return std::filesystem::current_path();
}

std::filesystem::path defaultSupportRoot() {
#ifdef _WIN32
    if (const wchar_t* appData = _wgetenv(L"APPDATA")) return appData;
    return homeDirectory() / "AppData" / "Roaming";
#elif defined(__APPLE__)
    return homeDirectory() / "Library" / "Application Support";
#else
    if (const char* xdg = std::getenv("XDG_DATA_HOME")) return xdg;
    return homeDirectory() / ".local" / "share";
#endif
}

bool isDirectory(const std::filesystem::path& path) {
    std::error_code ec;
    return std::filesystem::is_directory(path, ec);
}

}  // namespace

std::filesystem::path appSupportDirectory() {
    const std::filesystem::path root =
        gSupportRoot.empty() ? defaultSupportRoot() : gSupportRoot;
    return ensureDirectory(root / "YuwenDictation");
}

void setAppSupportRoot(const std::filesystem::path& root) {
    gSupportRoot = root;
}

std::filesystem::path ensureDirectory(const std::filesystem::path& path) {
    if (path.empty()) return path;
    std::error_code ec;
    std::filesystem::create_directories(path, ec);
    return path;
}

std::filesystem::path supportSubdirectory(const std::string& name) {
    return ensureDirectory(appSupportDirectory() / name);
}

std::filesystem::path executableDirectory() {
#ifdef _WIN32
    std::wstring buffer(MAX_PATH, L'\0');
    for (;;) {
        const DWORD length = GetModuleFileNameW(
            nullptr, buffer.data(), static_cast<DWORD>(buffer.size()));
        if (length == 0) break;
        if (static_cast<std::size_t>(length) < buffer.size()) {
            buffer.resize(length);
            return std::filesystem::path(buffer).parent_path();
        }
        buffer.resize(buffer.size() * 2);
    }
#elif defined(__APPLE__)
    char buffer[4096];
    uint32_t size = sizeof(buffer);
    if (_NSGetExecutablePath(buffer, &size) == 0) {
        std::error_code ec;
        const std::filesystem::path resolved =
            std::filesystem::weakly_canonical(buffer, ec);
        if (!ec) return resolved.parent_path();
        return std::filesystem::path(buffer).parent_path();
    }
#endif
    std::error_code ec;
    return std::filesystem::current_path(ec);
}

std::filesystem::path utf8Path(const std::string& utf8) {
    return std::filesystem::path(
        std::u8string(reinterpret_cast<const char8_t*>(utf8.data()), utf8.size()));
}

std::string sourceDirectory() {
#ifdef YWD_SOURCE_DIR
    return YWD_SOURCE_DIR;
#else
    return ".";
#endif
}

std::filesystem::path resourceRoot(const std::string& bundledSubdirectory) {
    std::filesystem::path exe = executableDirectory();
#ifdef __APPLE__
    const std::filesystem::path bundleResources = exe / ".." / "Resources";
    if (isDirectory(bundleResources)) return std::filesystem::weakly_canonical(bundleResources);
#endif
    const std::filesystem::path bundled = exe / bundledSubdirectory;
    if (isDirectory(bundled)) return bundled;
    const std::filesystem::path source = utf8Path(sourceDirectory());
    if (isDirectory(source)) return source;
    return exe;
}

std::filesystem::path dataDirectory(const std::string& bundledSubdirectory) {
#ifdef _WIN32
    if (const wchar_t* env = _wgetenv(L"YWD_DATA_DIR")) {
        if (*env) return env;
    }
#else
    if (const char* env = std::getenv("YWD_DATA_DIR")) {
        if (*env) return env;
    }
#endif
    return resourceRoot(bundledSubdirectory) / "data";
}

std::filesystem::path assetsDirectory(const std::string& bundledSubdirectory) {
    return resourceRoot(bundledSubdirectory) / "assets";
}

std::filesystem::path imagesDirectory(const std::string& bundledSubdirectory) {
    return resourceRoot(bundledSubdirectory) / "images";
}

std::filesystem::path scriptsDirectory(const std::string& bundledSubdirectory) {
    return resourceRoot(bundledSubdirectory) / "scripts";
}

}  // namespace ywd::platform
