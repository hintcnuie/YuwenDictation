#import "AudioService.h"

#import <AVFoundation/AVFoundation.h>

@interface AudioService ()
@property (nonatomic, copy) NSString* directory;
@property (nonatomic, strong) AVAudioPlayer* bgmPlayer;
@property (nonatomic, strong) NSMutableDictionary<NSString*, AVAudioPlayer*>* sfxCache;
@end

@implementation AudioService

- (instancetype)initWithDirectory:(NSString*)directory {
    self = [super init];
    if (self) {
        _directory = [directory stringByAppendingPathComponent:@"audio"];
        _sfxCache = [NSMutableDictionary dictionary];
        _musicEnabled = NO;
        _sfxEnabled = YES;
    }
    return self;
}

- (void)setMusicEnabled:(BOOL)musicEnabled {
    _musicEnabled = musicEnabled;
    if (!musicEnabled) {
        [self stopBGM];
    }
}

- (void)playBGM {
    if (!self.musicEnabled) return;
    if (self.bgmPlayer.isPlaying) return;
    if (!self.bgmPlayer) {
        NSString* path = [self.directory stringByAppendingPathComponent:@"bgm.wav"];
        NSError* error = nil;
        AVAudioPlayer* player = [[AVAudioPlayer alloc]
            initWithContentsOfURL:[NSURL fileURLWithPath:path]
                            error:&error];
        if (!player) return;
        player.numberOfLoops = -1;
        player.volume = 0.16;
        [player prepareToPlay];
        self.bgmPlayer = player;
    }
    [self.bgmPlayer play];
}

- (void)stopBGM {
    [self.bgmPlayer stop];
    self.bgmPlayer = nil;
}

- (void)playSFX:(NSString*)name {
    if (!self.sfxEnabled || name.length == 0) return;
    AVAudioPlayer* player = self.sfxCache[name];
    if (!player) {
        NSString* path = [self.directory stringByAppendingPathComponent:
                                         [name stringByAppendingString:@".wav"]];
        NSError* error = nil;
        player = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path]
                                                       error:&error];
        if (!player) return;
        player.volume = 0.42;
        [player prepareToPlay];
        self.sfxCache[name] = player;
    }
    player.currentTime = 0;
    [player play];
}

@end
