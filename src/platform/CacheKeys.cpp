#include "CacheKeys.h"

#include <algorithm>
#include <cctype>
#include <cstdio>

#include "VoiceProfiles.h"

namespace ywd::platform {
namespace {

std::string cacheKeyForVoice(const std::string& word, const std::string& voiceKey,
                             int rate, int pitch) {
    return fnv1a64Hex(word + "|" + voiceKey + "|" + std::to_string(rate) + "|" +
                      std::to_string(pitch));
}

}  // namespace

std::string fnv1a64Hex(std::string_view text) {
    unsigned long long hash = 1469598103934665603ULL;
    for (unsigned char c : text) {
        hash ^= c;
        hash *= 1099511628211ULL;
    }
    char buffer[17];
    std::snprintf(buffer, sizeof(buffer), "%016llx", hash);
    return buffer;
}

std::string edgeCacheKey(const std::string& word, const std::string& profile,
                         int rate, int pitch) {
    return cacheKeyForVoice(word, edgeCacheSegment(profile), rate, pitch);
}

std::string localCacheKey(const std::string& word, int rate, int pitch) {
    return cacheKeyForVoice(word, "TingtingLocal", rate, pitch);
}

std::string gatewayCacheKey(const std::string& word, const std::string& voice,
                            int rate, int pitch) {
    return cacheKeyForVoice(word, "Gateway-" + normalizeGatewayVoice(voice), rate,
                            pitch);
}

double gatewayDurationFactor(int rate) {
    const int clamped = std::clamp(rate, 100, 220);
    return std::clamp(145.0 / static_cast<double>(clamped), 0.5, 2.0);
}

std::string normalizeGatewayBaseUrl(const std::string& raw) {
    std::string base = trimVoiceText(raw);
    if (base.empty()) return {};
    if (base.find("://") == std::string::npos) {
        base = "http://" + base;
    }
    std::string lower = base;
    std::transform(lower.begin(), lower.end(), lower.begin(),
                   [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    if (lower.rfind("http://", 0) != 0 && lower.rfind("https://", 0) != 0) {
        return {};
    }
    while (!base.empty() && base.back() == '/') base.pop_back();
    return base;
}

bool looksLikeWav(std::string_view bytes) {
    return bytes.size() >= 44 && bytes.substr(0, 4) == "RIFF" &&
           bytes.substr(8, 4) == "WAVE";
}

}  // namespace ywd::platform
