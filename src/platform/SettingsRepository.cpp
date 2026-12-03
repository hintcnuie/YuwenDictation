#include "SettingsRepository.h"

#include <algorithm>

#include "Json.h"
#include "Paths.h"
#include "VoiceProfiles.h"

namespace ywd::platform {
namespace {

bool readNumber(const JsonValue& root, const char* key, double& out) {
    const JsonValue* value = root.find(key);
    if (!value) return false;
    if (value->isNumber()) {
        out = value->asDouble();
        return true;
    }
    return false;
}

bool readBool(const JsonValue& root, const char* key, bool& out) {
    const JsonValue* value = root.find(key);
    if (!value) return false;
    if (value->isBool()) {
        out = value->asBool();
        return true;
    }
    if (value->isNumber()) {
        out = value->asDouble() != 0.0;
        return true;
    }
    return false;
}

bool readString(const JsonValue& root, const char* key, std::string& out) {
    const JsonValue* value = root.find(key);
    if (!value || !value->isString()) return false;
    out = value->asString();
    return true;
}

}  // namespace

void AppSettings::clampToValidRange() {
    speechRate = std::clamp(speechRate, 100, 220);
    pitchBase = std::clamp(pitchBase, 30, 80);
    repeats = std::clamp(repeats, 1, 3);
    waitSeconds = std::clamp(waitSeconds, 3.0, 15.0);
    voiceVolume = std::clamp(voiceVolume, 0.0, 1.0);
    sfxVolume = std::clamp(sfxVolume, 0.0, 1.0);
    bgmVolume = std::clamp(bgmVolume, 0.0, 1.0);
    voiceProfile = normalizeVoiceProfile(voiceProfile);
    ttsProxy = trimVoiceText(ttsProxy);
    lanTtsBaseURL = trimVoiceText(lanTtsBaseURL);
    while (!lanTtsBaseURL.empty() && lanTtsBaseURL.back() == '/') {
        lanTtsBaseURL.pop_back();
    }
    lanTtsVoice = normalizeGatewayVoice(lanTtsVoice);
    if (theme.empty()) theme = "light-blue";
}

SettingsRepository::SettingsRepository(std::filesystem::path filePath)
    : path_(std::move(filePath)) {
    if (path_.has_parent_path()) ensureDirectory(path_.parent_path());
}

AppSettings SettingsRepository::load() const {
    AppSettings settings;
    std::string text;
    if (!readTextFile(path_, &text, nullptr)) return settings;
    auto parsed = JsonValue::parse(text, nullptr);
    if (!parsed || !parsed->isObject()) return settings;
    const JsonValue& root = *parsed;

    double number = 0.0;
    bool flag = false;
    if (readNumber(root, "speechRate", number)) settings.speechRate = static_cast<int>(number);
    if (readNumber(root, "pitchBase", number)) settings.pitchBase = static_cast<int>(number);
    if (readNumber(root, "repeats", number)) settings.repeats = static_cast<int>(number);
    if (readNumber(root, "waitSeconds", number)) settings.waitSeconds = number;
    if (readNumber(root, "voiceVolume", number)) settings.voiceVolume = number;
    if (readNumber(root, "sfxVolume", number)) settings.sfxVolume = number;
    if (readNumber(root, "bgmVolume", number)) settings.bgmVolume = number;
    if (readBool(root, "voiceEnabled", flag)) settings.voiceEnabled = flag;
    if (readBool(root, "sfxEnabled", flag)) settings.sfxEnabled = flag;
    if (readBool(root, "musicEnabled", flag)) settings.musicEnabled = flag;
    if (readBool(root, "focusMode", flag)) settings.focusMode = flag;
    if (readBool(root, "edgeTtsCacheEnabled", flag)) {
        settings.edgeTtsCacheEnabled = flag;
    }
    if (readBool(root, "lanTtsEnabled", flag)) settings.lanTtsEnabled = flag;

    std::string textValue;
    if (readString(root, "voiceProfile", textValue) && !textValue.empty()) {
        settings.voiceProfile = textValue;
    }
    if (readString(root, "ttsProxy", textValue)) settings.ttsProxy = textValue;
    if (readString(root, "lanTtsBaseURL", textValue)) settings.lanTtsBaseURL = textValue;
    if (readString(root, "lanTtsVoice", textValue) && !textValue.empty()) {
        settings.lanTtsVoice = textValue;
    }
    if (readString(root, "theme", textValue) && !textValue.empty()) {
        settings.theme = textValue;
    }

    settings.clampToValidRange();
    return settings;
}

bool SettingsRepository::save(const AppSettings& input, std::string* error) const {
    AppSettings settings = input;
    settings.clampToValidRange();

    JsonValue root = JsonValue::object();
    root.set("speechRate", JsonValue::integer(settings.speechRate));
    root.set("pitchBase", JsonValue::integer(settings.pitchBase));
    root.set("repeats", JsonValue::integer(settings.repeats));
    root.set("waitSeconds", JsonValue::number(settings.waitSeconds));
    root.set("voiceVolume", JsonValue::number(settings.voiceVolume));
    root.set("sfxVolume", JsonValue::number(settings.sfxVolume));
    root.set("bgmVolume", JsonValue::number(settings.bgmVolume));
    root.set("voiceEnabled", JsonValue::boolean(settings.voiceEnabled));
    root.set("sfxEnabled", JsonValue::boolean(settings.sfxEnabled));
    root.set("musicEnabled", JsonValue::boolean(settings.musicEnabled));
    root.set("focusMode", JsonValue::boolean(settings.focusMode));
    root.set("edgeTtsCacheEnabled", JsonValue::boolean(settings.edgeTtsCacheEnabled));
    root.set("voiceProfile", JsonValue::string(settings.voiceProfile));
    root.set("ttsProxy", JsonValue::string(settings.ttsProxy));
    root.set("lanTtsEnabled", JsonValue::boolean(settings.lanTtsEnabled));
    root.set("lanTtsBaseURL", JsonValue::string(settings.lanTtsBaseURL));
    root.set("lanTtsVoice", JsonValue::string(settings.lanTtsVoice));
    root.set("theme", JsonValue::string(settings.theme));

    return writeTextFile(path_, root.dump(2) + "\n", error);
}

}  // namespace ywd::platform
