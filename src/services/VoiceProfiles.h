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

// LAN tts-gateway (hintcnuie/tts-gateway). On 2026-11-30 the gateway switched
// from Kokoro to IndexTTS-2.5 (CUDA): the old Kokoro logical IDs (girl_9y,
// boy_8y, narrator_f, ...) now return 404. Only the voices below are valid.
// Keep in sync with GET /voices and docs/10-局域网TTS网关.md.
static inline NSString* YWDGatewayDefaultBaseURL(void) {
    return @"http://192.168.50.249:8080";
}

static inline NSArray<NSString*>* YWDGatewayVoiceIDs(void) {
    // Child voices first, then the experimental clone and narration voices.
    return @[
        @"girl_real", @"boy_hero", @"girl_jie", @"hero_boy",
        @"news_f", @"villain_m",
    ];
}

static inline NSString* YWDNormalizedGatewayVoice(NSString* voice) {
    NSString* trimmed = [(voice ?: @"") stringByTrimmingCharactersInSet:
                            [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return @"girl_real";

    // Migrate saved settings from the Kokoro-era logical IDs. Those voices
    // no longer exist on the IndexTTS gateway (they return 404).
    if ([@[@"girl_9y", @"girl_6y", @"girl_12y"] containsObject:trimmed]) {
        return @"girl_real";
    }
    if ([@[@"boy_8y", @"boy_12y"] containsObject:trimmed]) return @"boy_hero";
    if ([@[@"narrator_f", @"teacher_f"] containsObject:trimmed]) return @"news_f";
    if ([@"narrator_m" isEqualToString:trimmed]) return @"villain_m";
    return trimmed;
}

static inline NSString* YWDGatewayVoiceDisplayName(NSString* voice) {
    voice = YWDNormalizedGatewayVoice(voice);
    if ([voice isEqualToString:@"girl_real"]) return @"小真·真人女童";
    if ([voice isEqualToString:@"boy_hero"]) return @"小勇·真人男童";
    if ([voice isEqualToString:@"girl_jie"]) return @"小姐姐·真人女童";
    if ([voice isEqualToString:@"hero_boy"]) return @"主角男童（实验）";
    if ([voice isEqualToString:@"news_f"]) return @"新闻女声";
    if ([voice isEqualToString:@"villain_m"]) return @"低沉男声";
    return voice;  // custom voice registered on the gateway
}
