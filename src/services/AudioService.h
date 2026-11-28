#pragma once

#import <Foundation/Foundation.h>

@interface AudioService : NSObject

@property (nonatomic) BOOL musicEnabled;
@property (nonatomic) BOOL sfxEnabled;

- (instancetype)initWithDirectory:(NSString*)directory;
- (void)playBGM;
- (void)stopBGM;
- (void)playSFX:(NSString*)name;

@end
