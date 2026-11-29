#pragma once

#import <Foundation/Foundation.h>

// Pre-generated EdgeTTS voice profiles. Keep the identifiers, voice names,
// and cache-key segments in sync with scripts/edge_tts_pregen.py.
//
// Edge's free endpoint only exposes two childlike Chinese voices:
//   xiaoyi   -> zh-CN-XiaoyiNeural   (female, lively/cartoon)
//   yunxia   -> zh-CN-YunxiaNeural   (male child, cute/cartoon)
// Azure-only child voices (XiaoyouNeural / XiaoshuangNeural) return no audio
// from the Edge endpoint, so they are intentionally not offered here.

static inline NSString* YWDNormalizedVoiceProfile(NSString* profile) {
    if ([profile isEqualToString:@"yunxia"] || [profile isEqualToString:@"xiaoxiao"]) {
        return profile;
    }
    return @"xiaoyi";
}

static inline NSString* YWDEdgeVoiceNameForProfile(NSString* profile) {
    profile = YWDNormalizedVoiceProfile(profile);
    if ([profile isEqualToString:@"yunxia"]) return @"zh-CN-YunxiaNeural";
    if ([profile isEqualToString:@"xiaoxiao"]) return @"zh-CN-XiaoxiaoNeural";
    return @"zh-CN-XiaoyiNeural";
}

static inline NSString* YWDVoiceCacheKeyForProfile(NSString* profile) {
    profile = YWDNormalizedVoiceProfile(profile);
    if ([profile isEqualToString:@"yunxia"]) return @"Edge-Yunxia";
    if ([profile isEqualToString:@"xiaoxiao"]) return @"Edge-Xiaoxiao";
    return @"Edge-Xiaoyi";
}

static inline NSString* YWDVoiceProfileDisplayName(NSString* profile) {
    profile = YWDNormalizedVoiceProfile(profile);
    if ([profile isEqualToString:@"yunxia"]) return @"云夏·男童";
    if ([profile isEqualToString:@"xiaoxiao"]) return @"晓晓·温柔";
    return @"小艺·女童";
}

// LAN tts-gateway (hintcnuie/tts-gateway). The gateway exposes logical voice
// IDs from GET /voices; only the Kokoro Chinese voices are offered here
// (mock_tone and the IndexTTS clones are test/experimental). Keep the IDs in
// sync with docs/10-局域网TTS网关.md. The default mirrors the EdgeTTS xiaoyi
// profile: girl_9y -> zf_xiaoyi.
static inline NSString* YWDGatewayDefaultBaseURL(void) {
    return @"http://192.168.50.249:8080";
}

static inline NSArray<NSString*>* YWDGatewayVoiceIDs(void) {
    // Display order matters: child voices first, then adult narration.
    return @[
        @"girl_9y", @"boy_8y", @"girl_6y", @"boy_12y", @"girl_12y",
        @"narrator_f", @"narrator_m", @"teacher_f",
    ];
}

static inline NSString* YWDNormalizedGatewayVoice(NSString* voice) {
    NSString* trimmed = [(voice ?: @"") stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return trimmed.length > 0 ? trimmed : @"girl_9y";
}

static inline NSString* YWDGatewayVoiceDisplayName(NSString* voice) {
    voice = YWDNormalizedGatewayVoice(voice);
    if ([voice isEqualToString:@"girl_9y"]) return @"小艺·9~11岁女童";
    if ([voice isEqualToString:@"boy_8y"]) return @"云夏·8~10岁男童";
    if ([voice isEqualToString:@"girl_6y"]) return @"小贝·6~8岁女童";
    if ([voice isEqualToString:@"boy_12y"]) return @"云希·11~13岁男生";
    if ([voice isEqualToString:@"girl_12y"]) return @"小妮·12岁女生";
    if ([voice isEqualToString:@"narrator_f"]) return @"旁白·温柔女声";
    if ([voice isEqualToString:@"narrator_m"]) return @"旁白·稳重男声";
    if ([voice isEqualToString:@"teacher_f"]) return @"老师·讲解腔";
    return voice;  // custom voice registered on the gateway
}
