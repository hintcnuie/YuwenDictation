#import "SettingsStore.h"

#import <algorithm>

#import "VoiceProfiles.h"

@implementation AppSettings

- (instancetype)init {
    self = [super init];
    if (self) {
        _speechRate = 145;
        _pitchBase = 48;
        _repeats = 2;
        _waitSeconds = 7.0;
        _voiceVolume = 1.0;
        _sfxVolume = 0.42;
        _bgmVolume = 0.16;
        _voiceEnabled = YES;
        _sfxEnabled = YES;
        _musicEnabled = NO;
        _focusMode = NO;
        _edgeTtsCacheEnabled = YES;
        _voiceProfile = @"xiaoyi";
        _ttsProxy = @"";
        _theme = @"light-blue";
    }
    return self;
}

- (void)clampToValidRange {
    _speechRate = std::clamp<NSInteger>(_speechRate, 100, 220);
    _pitchBase = std::clamp<NSInteger>(_pitchBase, 30, 80);
    _repeats = std::clamp<NSInteger>(_repeats, 1, 3);
    _waitSeconds = std::clamp(_waitSeconds, 3.0, 15.0);
    _voiceVolume = std::clamp(_voiceVolume, 0.0, 1.0);
    _sfxVolume = std::clamp(_sfxVolume, 0.0, 1.0);
    _bgmVolume = std::clamp(_bgmVolume, 0.0, 1.0);
    _voiceProfile = YWDNormalizedVoiceProfile(_voiceProfile);
    if (!_ttsProxy) _ttsProxy = @"";
    _ttsProxy = [_ttsProxy stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (_theme.length == 0) _theme = @"light-blue";
}

@end

@interface SettingsStore ()
@property (nonatomic, copy) NSString* directory;
@property (nonatomic, copy) NSString* path;
@end

@implementation SettingsStore

- (instancetype)initWithDirectory:(NSString*)directory {
    self = [super init];
    if (self) {
        _directory = directory;
        [[NSFileManager defaultManager] createDirectoryAtPath:directory
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
        _path = [directory stringByAppendingPathComponent:@"settings.json"];
    }
    return self;
}

- (AppSettings*)loadSettings {
    AppSettings* settings = [[AppSettings alloc] init];
    NSData* data = [NSData dataWithContentsOfFile:self.path];
    if (data.length == 0) return settings;
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![json isKindOfClass:[NSDictionary class]]) return settings;
    NSDictionary* dict = (NSDictionary*)json;

    NSNumber* (^num)(NSString*) = ^NSNumber*(NSString* key) {
        id value = dict[key];
        return [value isKindOfClass:[NSNumber class]] ? (NSNumber*)value : nil;
    };
    NSNumber* speechRate = num(@"speechRate");
    NSNumber* pitchBase = num(@"pitchBase");
    NSNumber* repeats = num(@"repeats");
    NSNumber* waitSeconds = num(@"waitSeconds");
    NSNumber* voiceVolume = num(@"voiceVolume");
    NSNumber* sfxVolume = num(@"sfxVolume");
    NSNumber* bgmVolume = num(@"bgmVolume");
    NSNumber* voiceEnabled = num(@"voiceEnabled");
    NSNumber* sfxEnabled = num(@"sfxEnabled");
    NSNumber* musicEnabled = num(@"musicEnabled");
    NSNumber* focusMode = num(@"focusMode");
    NSNumber* edgeTtsCacheEnabled = num(@"edgeTtsCacheEnabled");

    if (speechRate) settings.speechRate = speechRate.integerValue;
    if (pitchBase) settings.pitchBase = pitchBase.integerValue;
    if (repeats) settings.repeats = repeats.integerValue;
    if (waitSeconds) settings.waitSeconds = waitSeconds.doubleValue;
    if (voiceVolume) settings.voiceVolume = voiceVolume.doubleValue;
    if (sfxVolume) settings.sfxVolume = sfxVolume.doubleValue;
    if (bgmVolume) settings.bgmVolume = bgmVolume.doubleValue;
    if (voiceEnabled) settings.voiceEnabled = voiceEnabled.boolValue;
    if (sfxEnabled) settings.sfxEnabled = sfxEnabled.boolValue;
    if (musicEnabled) settings.musicEnabled = musicEnabled.boolValue;
    if (focusMode) settings.focusMode = focusMode.boolValue;
    if (edgeTtsCacheEnabled) settings.edgeTtsCacheEnabled = edgeTtsCacheEnabled.boolValue;
    NSString* voiceProfile = dict[@"voiceProfile"];
    if ([voiceProfile isKindOfClass:[NSString class]] && voiceProfile.length > 0) {
        settings.voiceProfile = voiceProfile;
    }
    NSString* ttsProxy = dict[@"ttsProxy"];
    if ([ttsProxy isKindOfClass:[NSString class]]) {
        settings.ttsProxy = ttsProxy;
    }
    NSString* theme = dict[@"theme"];
    if ([theme isKindOfClass:[NSString class]] && theme.length > 0) {
        settings.theme = theme;
    }
    [settings clampToValidRange];
    return settings;
}

- (BOOL)saveSettings:(AppSettings*)settings error:(NSError**)error {
    [settings clampToValidRange];
    NSDictionary* dict = @{
        @"speechRate": @(settings.speechRate),
        @"pitchBase": @(settings.pitchBase),
        @"repeats": @(settings.repeats),
        @"waitSeconds": @(settings.waitSeconds),
        @"voiceVolume": @(settings.voiceVolume),
        @"sfxVolume": @(settings.sfxVolume),
        @"bgmVolume": @(settings.bgmVolume),
        @"voiceEnabled": @(settings.voiceEnabled),
        @"sfxEnabled": @(settings.sfxEnabled),
        @"musicEnabled": @(settings.musicEnabled),
        @"focusMode": @(settings.focusMode),
        @"edgeTtsCacheEnabled": @(settings.edgeTtsCacheEnabled),
        @"voiceProfile": settings.voiceProfile ?: @"xiaoyi",
        @"ttsProxy": settings.ttsProxy ?: @"",
        @"theme": settings.theme ?: @"light-blue",
    };
    NSData* data = [NSJSONSerialization dataWithJSONObject:dict
                                                   options:NSJSONWritingPrettyPrinted |
                                                           NSJSONWritingSortedKeys
                                                     error:error];
    if (!data) return NO;
    return [data writeToFile:self.path options:NSDataWritingAtomic error:error];
}

@end
