#pragma once

#import <Foundation/Foundation.h>

#include "Models.h"

@interface ProgressStore : NSObject

@property (nonatomic, copy) NSString* filePath;

- (instancetype)initWithDirectory:(NSString*)directory;

- (GameProfile)loadProfile;
- (void)saveProfile:(const GameProfile&)profile;

@end
