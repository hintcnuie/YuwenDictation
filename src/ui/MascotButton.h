#pragma once

#import <Cocoa/Cocoa.h>

@interface MascotButton : NSButton

- (instancetype)initWithImagePath:(NSString*)path;
- (void)pulse;

@end
