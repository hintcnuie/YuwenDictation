#pragma once

#include <filesystem>
#include <string>

namespace ywd::platform {

// Portable counterpart of src/services/SettingsStore.h (AppSettings). The JSON
// schema is identical, so settings.json can be shared between the AppKit and
// Qt builds on the same machine.
struct AppSettings {
    int speechRate = 145;        // 100...220
    int pitchBase = 48;          // 30...80
    int repeats = 2;             // 1...3
    double waitSeconds = 7.0;    // 3...15
    double voiceVolume = 1.0;    // 0...1
    double sfxVolume = 0.42;     // 0...1
    double bgmVolume = 0.16;     // 0...1
    bool voiceEnabled = true;
    bool sfxEnabled = true;
    bool musicEnabled = false;
    bool focusMode = false;
    bool edgeTtsCacheEnabled = true;
    bool lanTtsEnabled = false;
    std::string voiceProfile = "xiaoyi";
    std::string ttsProxy;
    std::string lanTtsBaseURL = "http://192.168.50.249:8080";
    std::string lanTtsVoice = "girl_real";
    std::string theme = "light-blue";

    void clampToValidRange();
};

class SettingsRepository {
public:
    explicit SettingsRepository(std::filesystem::path filePath);

    const std::filesystem::path& path() const { return path_; }

    AppSettings load() const;
    bool save(const AppSettings& settings, std::string* error = nullptr) const;

private:
    std::filesystem::path path_;
};

}  // namespace ywd::platform
