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
