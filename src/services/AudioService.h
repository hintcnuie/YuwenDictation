#pragma once

#import <Foundation/Foundation.h>

@interface AudioService : NSObject

@property (nonatomic) BOOL musicEnabled;
@property (nonatomic) BOOL sfxEnabled;
@property (nonatomic) double bgmVolume;
@property (nonatomic) double sfxVolume;

- (instancetype)initWithDirectory:(NSString*)directory;
- (void)playBGM;
- (void)stopBGM;
- (void)playSFX:(NSString*)name;

@end
