#import "TtsService.h"

#import <AVFoundation/AVFoundation.h>

#import "VoiceProfiles.h"

namespace {

NSString* fnvKey(NSString* text) {
    uint64_t h = 1469598103934665603ULL;
    const char* utf8 = text.UTF8String;
    for (const char* p = utf8; p && *p; ++p) {
        h ^= static_cast<unsigned char>(*p);
        h *= 1099511628211ULL;
    }
    return [NSString stringWithFormat:@"%016llx", h];
}

NSString* cacheKeyForVoice(NSString* word, NSString* voiceKey, NSInteger rate, NSInteger pitch) {
    return fnvKey([NSString stringWithFormat:@"%@|%@|%ld|%ld",
                                              word,
                                              voiceKey,
                                              (long)rate,
                                              (long)pitch]);
}

NSError* ttsError(NSString* message) {
    return [NSError errorWithDomain:@"YWDTts"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

}  // namespace

@interface TtsService ()
@property (nonatomic, copy) NSString* directory;
@property (nonatomic, strong) AVAudioPlayer* player;
@end

@implementation TtsService

- (instancetype)initWithDirectory:(NSString*)directory {
    self = [super init];
    if (self) {
        _directory = directory;
        _speechRate = 145;
        _pitchBase = 48;
        _volume = 1.0;
        _cacheEnabled = YES;
        _voiceProfile = @"xiaoyi";
        [[NSFileManager defaultManager] createDirectoryAtPath:directory
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
    }
    return self;
}

+ (NSString*)edgeCacheKeyForWord:(NSString*)word
                         profile:(NSString*)profile
                            rate:(NSInteger)rate
                           pitch:(NSInteger)pitch {
    return cacheKeyForVoice(word, YWDVoiceCacheKeyForProfile(profile), rate, pitch);
}

+ (NSString*)localCacheKeyForWord:(NSString*)word
                             rate:(NSInteger)rate
                            pitch:(NSInteger)pitch {
    return cacheKeyForVoice(word, @"TingtingLocal", rate, pitch);
}

- (nullable NSString*)prepareWord:(NSString*)word error:(NSError**)error {
    if (word.length == 0) {
        if (error) *error = ttsError(@"词语为空");
        return nil;
    }

    const NSInteger rate = MAX(100, MIN(220, self.speechRate));
    const NSInteger pitch = MAX(30, MIN(80, self.pitchBase));
    NSFileManager* fm = [NSFileManager defaultManager];

    // Pre-generated EdgeTTS audio lives under a profile-specific key. Local
    // `say` fallbacks always use TingtingLocal, so a cached local clip can
    // never be mistaken for a downloaded EdgeTTS clip (and prewarm never
    // skips a word just because it was once played with the system voice).
    if (self.cacheEnabled) {
        NSString* edgeKey = [TtsService edgeCacheKeyForWord:word
                                                    profile:self.voiceProfile
                                                       rate:rate
                                                      pitch:pitch];
        NSString* edgePath = [self.directory stringByAppendingPathComponent:
                                                  [edgeKey stringByAppendingString:@".wav"]];
        if ([fm fileExistsAtPath:edgePath]) {
            return edgePath;
        }
    }

    NSString* key = [TtsService localCacheKeyForWord:word rate:rate pitch:pitch];
    NSString* wavPath = [self.directory stringByAppendingPathComponent:
                                          [key stringByAppendingString:@".wav"]];
    if ([fm fileExistsAtPath:wavPath]) {
        return wavPath;
    }

    NSString* aiffPath = [self.directory stringByAppendingPathComponent:
                                           [key stringByAppendingString:@".aiff"]];
    NSString* spoken = [NSString stringWithFormat:@"[[pbas %ld]] %@。", (long)pitch, word];

    BOOL ok = [self runSay:spoken rate:rate output:aiffPath error:error];
    if (!ok) {
        // Some systems ignore embedded commands; retry without it.
        ok = [self runSay:[NSString stringWithFormat:@"%@。", word]
                      rate:rate
                    output:aiffPath
                     error:error];
    }
    if (!ok) return nil;

    NSTask* convert = [[NSTask alloc] init];
    convert.executableURL = [NSURL fileURLWithPath:@"/usr/bin/afconvert"];
    convert.arguments = @[@"-f", @"WAVE", @"-d", @"LEI16@22050", aiffPath, wavPath];
    NSPipe* pipe = [NSPipe pipe];
    convert.standardError = pipe;
    NSError* launchError = nil;
    if (![convert launchAndReturnError:&launchError]) {
        if (error) *error = launchError ?: ttsError(@"无法运行 afconvert");
        return nil;
    }
    [convert waitUntilExit];
    [fm removeItemAtPath:aiffPath error:nil];

    if (convert.terminationStatus != 0 || ![fm fileExistsAtPath:wavPath]) {
        if (error) {
            NSData* errData = [pipe.fileHandleForReading readDataToEndOfFile];
            NSString* msg = [[NSString alloc] initWithData:errData encoding:NSUTF8StringEncoding];
            *error = ttsError(msg.length ? msg : @"音频转换失败");
        }
        return nil;
    }
    return wavPath;
}

- (BOOL)runSay:(NSString*)text
          rate:(NSInteger)rate
        output:(NSString*)path
         error:(NSError**)error {
    NSTask* task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/say"];
    task.arguments = @[
        @"-v", @"Tingting",
        @"-r", [NSString stringWithFormat:@"%ld", (long)rate],
        @"-o", path,
        text,
    ];
    NSPipe* pipe = [NSPipe pipe];
    task.standardError = pipe;
    NSError* launchError = nil;
    if (![task launchAndReturnError:&launchError]) {
        if (error) *error = launchError ?: ttsError(@"无法运行 say");
        return NO;
    }
    [task waitUntilExit];
    if (task.terminationStatus != 0) {
        if (error) {
            NSData* errData = [pipe.fileHandleForReading readDataToEndOfFile];
            NSString* msg = [[NSString alloc] initWithData:errData encoding:NSUTF8StringEncoding];
            *error = ttsError(msg.length ? msg : @"语音生成失败");
        }
        return NO;
    }
    return [[NSFileManager defaultManager] fileExistsAtPath:path];
}

- (NSTimeInterval)playFile:(NSString*)path error:(NSError**)error {
    if (path.length == 0) {
        if (error) *error = ttsError(@"音频路径为空");
        return 0.0;
    }
    NSError* playerError = nil;
    AVAudioPlayer* player = [[AVAudioPlayer alloc]
        initWithContentsOfURL:[NSURL fileURLWithPath:path]
                        error:&playerError];
    if (!player) {
        if (error) *error = playerError ?: ttsError(@"无法播放音频");
        return 0.0;
    }
    [player prepareToPlay];
    player.volume = MAX(0.0, MIN(1.0, self.volume));
    self.player = player;
    if (!self.muted) {
        [player play];
    }
    return player.duration;
}

- (void)stop {
    [self.player stop];
    self.player = nil;
}

@end
