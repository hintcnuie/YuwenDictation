#pragma once

#import <Foundation/Foundation.h>

@interface TtsService : NSObject

@property (nonatomic) BOOL muted;
@property (nonatomic) NSInteger speechRate;   // words per minute, 100...220
@property (nonatomic) NSInteger pitchBase;    // say [[pbas N]], 30...80
@property (nonatomic) double volume;          // 0...1
@property (nonatomic) BOOL cacheEnabled;      // use pre-generated EdgeTTS WAV cache
@property (nonatomic, copy) NSString* voiceProfile;  // xiaoyi / yunxia / xiaoxiao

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

- (nullable NSString*)prepareWord:(NSString*)word error:(NSError**)error;
- (NSTimeInterval)playFile:(NSString*)path error:(NSError**)error;
- (void)stop;

@end
