#pragma once

#import <Foundation/Foundation.h>

@interface AppSettings : NSObject

@property (nonatomic) NSInteger speechRate;      // 100...220, default 145
@property (nonatomic) NSInteger pitchBase;       // 30...80, default 48
@property (nonatomic) NSInteger repeats;         // 1...3, default 2
@property (nonatomic) double waitSeconds;        // 3...15, default 7
@property (nonatomic) double voiceVolume;        // 0...1
@property (nonatomic) double sfxVolume;          // 0...1
@property (nonatomic) double bgmVolume;          // 0...1
@property (nonatomic) BOOL voiceEnabled;
@property (nonatomic) BOOL sfxEnabled;
@property (nonatomic) BOOL musicEnabled;
@property (nonatomic) BOOL focusMode;
@property (nonatomic) BOOL edgeTtsCacheEnabled;
@property (nonatomic, copy) NSString* voiceProfile;  // xiaoyi / yunxia / xiaoxiao
@property (nonatomic, copy) NSString* ttsProxy;      // optional http(s) proxy for prewarm
@property (nonatomic) BOOL lanTtsEnabled;            // use LAN tts-gateway, default NO
@property (nonatomic, copy) NSString* lanTtsBaseURL; // default http://192.168.50.249:8080
@property (nonatomic, copy) NSString* lanTtsVoice;   // gateway voice id, default girl_real (IndexTTS)
@property (nonatomic, copy) NSString* theme;

- (void)clampToValidRange;

@end

@interface SettingsStore : NSObject

@property (nonatomic, readonly) NSString* path;

- (instancetype)initWithDirectory:(NSString*)directory;
- (AppSettings*)loadSettings;
- (BOOL)saveSettings:(AppSettings*)settings error:(NSError**)error;

@end
