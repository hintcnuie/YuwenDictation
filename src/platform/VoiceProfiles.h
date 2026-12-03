#pragma once

#include <string>
#include <vector>

namespace ywd::platform {

// Portable copy of src/services/VoiceProfiles.h. Keep identifiers, gateway
// voice IDs, and cache-key segments in sync with the macOS app, scripts, and
// docs/10-局域网TTS网关.md.

inline std::string trimVoiceText(const std::string& text) {
    const char* whitespace = " \t\r\n";
    const std::size_t begin = text.find_first_not_of(whitespace);
    if (begin == std::string::npos) return {};
    const std::size_t end = text.find_last_not_of(whitespace);
    return text.substr(begin, end - begin + 1);
}

inline std::string normalizeVoiceProfile(const std::string& profile) {
    if (profile == "yunxia" || profile == "xiaoxiao") return profile;
    return "xiaoyi";
}

inline std::string edgeVoiceName(const std::string& profile) {
    const std::string normalized = normalizeVoiceProfile(profile);
    if (normalized == "yunxia") return "zh-CN-YunxiaNeural";
    if (normalized == "xiaoxiao") return "zh-CN-XiaoxiaoNeural";
    return "zh-CN-XiaoyiNeural";
}

inline std::string edgeCacheSegment(const std::string& profile) {
    const std::string normalized = normalizeVoiceProfile(profile);
    if (normalized == "yunxia") return "Edge-Yunxia";
    if (normalized == "xiaoxiao") return "Edge-Xiaoxiao";
    return "Edge-Xiaoyi";
}

inline std::string voiceProfileDisplayName(const std::string& profile) {
    const std::string normalized = normalizeVoiceProfile(profile);
    if (normalized == "yunxia") return "云夏·男童";
    if (normalized == "xiaoxiao") return "晓晓·温柔";
    return "小艺·女童";
}

inline std::string gatewayDefaultBaseUrl() {
    return "http://192.168.50.249:8080";
}

inline const std::vector<std::string>& gatewayVoiceIds() {
    static const std::vector<std::string> ids = {
        "girl_real", "boy_hero", "girl_jie", "hero_boy", "news_f", "villain_m",
    };
    return ids;
}

inline std::string normalizeGatewayVoice(const std::string& voice) {
    const std::string trimmed = trimVoiceText(voice);
    if (trimmed.empty()) return "girl_real";
    if (trimmed == "girl_9y" || trimmed == "girl_6y" || trimmed == "girl_12y") {
        return "girl_real";
    }
    if (trimmed == "boy_8y" || trimmed == "boy_12y") return "boy_hero";
    if (trimmed == "narrator_f" || trimmed == "teacher_f") return "news_f";
    if (trimmed == "narrator_m") return "villain_m";
    return trimmed;
}

inline bool isKnownGatewayVoice(const std::string& voice) {
    const std::string normalized = normalizeGatewayVoice(voice);
    for (const std::string& id : gatewayVoiceIds()) {
        if (normalized == id) return true;
    }
    return false;
}

inline std::string gatewayVoiceDisplayName(const std::string& voice) {
    const std::string normalized = normalizeGatewayVoice(voice);
    if (normalized == "girl_real") return "小真·真人女童";
    if (normalized == "boy_hero") return "小勇·真人男童";
    if (normalized == "girl_jie") return "小姐姐·真人女童";
    if (normalized == "hero_boy") return "主角男童（实验）";
    if (normalized == "news_f") return "新闻女声";
    if (normalized == "villain_m") return "低沉男声";
    return normalized;
}

}  // namespace ywd::platform
