#import "MascotButton.h"

#import <QuartzCore/QuartzCore.h>

@implementation MascotButton

- (instancetype)initWithImagePath:(NSString*)path {
    self = [super initWithFrame:NSMakeRect(0, 0, 48, 48)];
    if (self) {
        self.bordered = NO;
        self.imagePosition = NSImageOnly;
        self.imageScaling = NSImageScaleProportionallyUpOrDown;
        self.wantsLayer = YES;
        NSImage* image = [[NSImage alloc] initWithContentsOfFile:path];
        if (image) {
            self.image = image;
        } else {
            self.title = @"🌻";
        }

        CAKeyframeAnimation* bob =
            [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.y"];
        bob.values = @[@0.0, @-4.0, @0.0];
        bob.duration = 1.8;
        bob.repeatCount = HUGE_VALF;
        bob.timingFunction =
            [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [self.layer addAnimation:bob forKey:@"mascot.bob"];
    }
    return self;
}

- (void)pulse {
    CAKeyframeAnimation* pulse =
        [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
    pulse.values = @[@1.0, @1.12, @1.0];
    pulse.duration = 0.35;
    pulse.timingFunction =
        [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [self.layer addAnimation:pulse forKey:@"mascot.pulse"];
}

@end
