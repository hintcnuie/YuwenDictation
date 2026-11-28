#pragma once

#import <Cocoa/Cocoa.h>

@interface MainViewController : NSViewController
// Headless UI construction smoke test (no audio, no profile writes).
- (void)ywd_smokeTestPages;
@end
