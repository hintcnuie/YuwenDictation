#pragma once

#import <Foundation/Foundation.h>

@interface TtsService : NSObject

@property (nonatomic) BOOL muted;
@property (nonatomic) NSInteger speechRate;   // words per minute, 100...220
@property (nonatomic) NSInteger pitchBase;    // say [[pbas N]], 30...80
@property (nonatomic) double volume;          // 0...1
@property (nonatomic) BOOL cacheEnabled;      // use pre-generated EdgeTTS WAV cache
@property (nonatomic, copy) NSString* voiceProfile;  // xiaoyi / yunxia / xiaoxiao

// Optional LAN TTS gateway (self-hosted, see docs/10-局域网TTS网关.md).
// When enabled, prepareWord looks for a gateway clip first, tries a live
// synthesis on a cache miss, and only then falls back to EdgeTTS cache and
// the local Tingting voice. Disabled by default to keep the app offline.
@property (nonatomic) BOOL gatewayEnabled;
@property (nonatomic, copy) NSString* gatewayBaseURL;  // e.g. http://192.168.50.249:8080
@property (nonatomic, copy) NSString* gatewayVoice;    // e.g. girl_real / boy_hero / girl_jie (IndexTTS)
@property (nonatomic) NSTimeInterval gatewayTimeout;   // seconds, default 12

- (instancetype)initWithDirectory:(NSString*)directory;

// Cache-key helpers shared with scripts/edge_tts_pregen.py and the self-test.
// EdgeTTS cache:  fnv1a64("<word>|Edge-<Profile>|<rate>|<pitch>")
// Local fallback: fnv1a64("<word>|TingtingLocal|<rate>|<pitch>")
+ (NSString*)edgeCacheKeyForWord:(NSString*)word
                         profile:(NSString*)profile
                            rate:(NSInteger)rate
                           pitch:(NSInteger)pitch;
+ (NSString*)localCacheKeyForWord:(NSString*)word
                             rate:(NSInteger)rate
                            pitch:(NSInteger)pitch;
// LAN gateway:    fnv1a64("<word>|Gateway-<voice>|<rate>|<pitch>")
+ (NSString*)gatewayCacheKeyForWord:(NSString*)word
                              voice:(NSString*)voice
                               rate:(NSInteger)rate
                              pitch:(NSInteger)pitch;

// IndexTTS honors duration_factor (>1 slows down), not speed. The app maps
// its speech rate (100...220, 145 = normal) to this factor.
+ (double)gatewayDurationFactorForRate:(NSInteger)rate;

// Cached gateway WAV path for the current voice/rate/pitch, or nil when the
// gateway is disabled. The file may or may not exist.
- (nullable NSString*)gatewayCachedPathForWord:(NSString*)word;

// Synchronous gateway synthesis (network). Writes the WAV atomically to the
// gateway cache. force=YES re-downloads even when the cache file exists.
- (BOOL)fetchGatewayWord:(NSString*)word force:(BOOL)force error:(NSError**)error;

// Synchronous GET /health + /voices. Used by the settings "检测服务" button.
- (BOOL)probeGatewayWithSummary:(NSString**)summary error:(NSError**)error;

- (nullable NSString*)prepareWord:(NSString*)word error:(NSError**)error;
- (NSTimeInterval)playFile:(NSString*)path error:(NSError**)error;
- (void)stop;

@end
