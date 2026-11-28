#pragma once

#import <Foundation/Foundation.h>

@interface TtsService : NSObject

@property (nonatomic) BOOL muted;

- (instancetype)initWithDirectory:(NSString*)directory;

- (nullable NSString*)prepareWord:(NSString*)word error:(NSError**)error;
- (NSTimeInterval)playFile:(NSString*)path error:(NSError**)error;
- (void)stop;

@end
