#pragma once

#import <Foundation/Foundation.h>

@interface TtsService : NSObject

@property (nonatomic) BOOL muted;
@property (nonatomic) NSInteger speechRate;   // words per minute, 100...220
@property (nonatomic) NSInteger pitchBase;    // say [[pbas N]], 30...80
@property (nonatomic) double volume;          // 0...1
@property (nonatomic) BOOL cacheEnabled;      // use pre-generated WAV cache

- (instancetype)initWithDirectory:(NSString*)directory;

- (nullable NSString*)prepareWord:(NSString*)word error:(NSError**)error;
- (NSTimeInterval)playFile:(NSString*)path error:(NSError**)error;
- (void)stop;

@end
