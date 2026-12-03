#pragma once

#include <string>
#include <string_view>

namespace ywd::platform {

// FNV-1a 64-bit, printed as 16 lowercase hex digits. Must match
// src/services/TtsService.mm, scripts/edge_tts_pregen.py, and
// scripts/tts_gateway_probe.py.
std::string fnv1a64Hex(std::string_view text);

// EdgeTTS cache:  fnv1a64("<word>|Edge-<Xiaoyi|Yunxia|Xiaoxiao>|<rate>|<pitch>")
std::string edgeCacheKey(const std::string& word, const std::string& profile,
                         int rate, int pitch);

// Local TTS:      fnv1a64("<word>|TingtingLocal|<rate>|<pitch>")
std::string localCacheKey(const std::string& word, int rate, int pitch);

// LAN gateway:    fnv1a64("<word>|Gateway-<voice>|<rate>|<pitch>")
std::string gatewayCacheKey(const std::string& word, const std::string& voice,
                            int rate, int pitch);

// IndexTTS duration_factor (>1 slower) for the app's 100...220 wpm rate.
double gatewayDurationFactor(int rate);

// Trims, prepends http:// to bare host:port values, strips trailing slashes,
// and returns "" for unsupported schemes.
std::string normalizeGatewayBaseUrl(const std::string& raw);

bool looksLikeWav(std::string_view bytes);

}  // namespace ywd::platform
