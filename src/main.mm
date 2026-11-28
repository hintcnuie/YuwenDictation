#import <Cocoa/Cocoa.h>

#include <cstring>

#import "AppDelegate.h"
#import "MainViewController.h"
#include "SelfTest.h"

int main(int argc, const char* argv[]) {
    for (int i = 1; i < argc; ++i) {
        if (std::strcmp(argv[i], "--self-test") == 0) {
            return YWD_RunSelfTest();
        }
        if (std::strcmp(argv[i], "--ui-smoke") == 0) {
            @autoreleasepool {
                [NSApplication sharedApplication];
                MainViewController* controller = [[MainViewController alloc] init];
                [controller loadViewIfNeeded];
                [controller ywd_smokeTestPages];
                NSLog(@"UI SMOKE PASSED");
            }
            return 0;
        }
    }
    @autoreleasepool {
        NSApplication* app = [NSApplication sharedApplication];
        AppDelegate* delegate = [[AppDelegate alloc] init];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
