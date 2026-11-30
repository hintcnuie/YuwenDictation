#import "TtsService.h"

#import <AVFoundation/AVFoundation.h>

#include <cstring>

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

NSString* trimText(NSString* text) {
    return [(text ?: @"") stringByTrimmingCharactersInSet:
                               [NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

// Returns a scheme-qualified base URL without a trailing slash, or @"" when
// the value is empty/unsupported. Bare host:port gets http:// prepended.
NSString* normalizedGatewayBase(NSString* raw) {
    NSString* base = trimText(raw);
    if (base.length == 0) return @"";
    if ([base rangeOfString:@"://"].location == NSNotFound) {
        base = [@"http://" stringByAppendingString:base];
    }
    NSString* lower = base.lowercaseString;
    if (![lower hasPrefix:@"http://"] && ![lower hasPrefix:@"https://"]) return @"";
    while (base.length > 0 && [base hasSuffix:@"/"]) {
        base = [base substringToIndex:base.length - 1];
    }
    return base;
}

NSString* gatewayErrorMessage(NSData* body, NSInteger status) {
    if (body.length > 0) {
        id json = [NSJSONSerialization JSONObjectWithData:body options:0 error:nil];
        if ([json isKindOfClass:[NSDictionary class]]) {
            id detail = ((NSDictionary*)json)[@"detail"];
            if ([detail isKindOfClass:[NSString class]] && [detail length] > 0) return detail;
            if ([detail isKindOfClass:[NSArray class]]) {
                NSMutableArray<NSString*>* parts = [NSMutableArray array];
                for (id item in (NSArray*)detail) {
                    if ([item isKindOfClass:[NSDictionary class]]) {
                        NSString* msg = ((NSDictionary*)item)[@"msg"];
                        if (msg.length > 0) [parts addObject:msg];
                    }
                }
                if (parts.count > 0) return [parts componentsJoinedByString:@"；"];
            }
            id message = ((NSDictionary*)json)[@"error"] ?: ((NSDictionary*)json)[@"message"];
            if ([message isKindOfClass:[NSString class]] && [message length] > 0) return message;
        }
        NSString* text = [[NSString alloc] initWithData:body encoding:NSUTF8StringEncoding];
        text = trimText(text);
        if (text.length > 0 && text.length <= 200) return text;
    }
    return [NSString stringWithFormat:@"HTTP %ld", (long)status];
}

BOOL looksLikeWav(NSData* data) {
    if (data.length < 44) return NO;
    const unsigned char* bytes = static_cast<const unsigned char*>(data.bytes);
    return memcmp(bytes, "RIFF", 4) == 0 && memcmp(bytes + 8, "WAVE", 4) == 0;
}

// Blocking HTTP helper used by the synchronous TtsService API. The session's
// completion handler runs on its own queue, so blocking here is safe from both
// the main thread and the dictation prefetch queue.
NSData* syncHTTP(NSString* urlString, NSString* method, NSData* body,
                 NSTimeInterval timeout, NSInteger* outStatus, NSError** outError) {
    NSURL* url = [NSURL URLWithString:urlString];
    if (!url) {
        if (outError) *outError = ttsError(@"无效的局域网语音网关地址");
        return nil;
    }
    NSMutableURLRequest* request = [NSMutableURLRequest
        requestWithURL:url
           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
       timeoutInterval:timeout];
    request.HTTPMethod = method;
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if (body) {
        request.HTTPBody = body;
        [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    }

    __block NSData* responseData = nil;
    __block NSError* taskError = nil;
    __block NSInteger status = 0;
    dispatch_semaphore_t semaphore = dispatch_semaphore_create(0);
    NSURLSessionDataTask* task = [[NSURLSession sharedSession]
        dataTaskWithRequest:request
          completionHandler:^(NSData* data, NSURLResponse* response, NSError* error) {
        responseData = data;
        taskError = error;
        if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
            status = [(NSHTTPURLResponse*)response statusCode];
        }
        dispatch_semaphore_signal(semaphore);
    }];
    [task resume];

    const int64_t waitNanos = (int64_t)((timeout + 3.0) * NSEC_PER_SEC);
    if (dispatch_semaphore_wait(semaphore, dispatch_time(DISPATCH_TIME_NOW, waitNanos)) != 0) {
        [task cancel];
        if (outStatus) *outStatus = 0;
        if (outError) *outError = ttsError(@"局域网语音服务响应超时");
        return nil;
    }
    if (outStatus) *outStatus = status;
    if (taskError) {
        if (outError) {
            *outError = ttsError([NSString stringWithFormat:@"无法连接局域网语音服务：%@",
                                                            taskError.localizedDescription ?: @"未知错误"]);
        }
        return nil;
    }
    return responseData;
}

}  // namespace

@interface TtsService ()
@property (nonatomic, copy) NSString* directory;
@property (nonatomic, strong) AVAudioPlayer* player;
@property (nonatomic, strong) NSDate* gatewayCooldownUntil;
@property (nonatomic, copy) NSString* gatewayCooldownBaseURL;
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
        _gatewayEnabled = NO;
        _gatewayBaseURL = YWDGatewayDefaultBaseURL();
        _gatewayVoice = @"girl_real";
        _gatewayTimeout = 12.0;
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

+ (NSString*)gatewayCacheKeyForWord:(NSString*)word
                              voice:(NSString*)voice
                               rate:(NSInteger)rate
                              pitch:(NSInteger)pitch {
    NSString* segment = [@"Gateway-" stringByAppendingString:
                                     YWDNormalizedGatewayVoice(voice)];
    return cacheKeyForVoice(word, segment, rate, pitch);
}

+ (double)gatewayDurationFactorForRate:(NSInteger)rate {
    rate = MAX(100, MIN(220, rate));
    // IndexTTS duration_factor: >1 is slower. 145 wpm is the neutral point.
    return MAX(0.5, MIN(2.0, 145.0 / (double)rate));
}

- (nullable NSString*)gatewayCachedPathForWord:(NSString*)word {
    if (!self.gatewayEnabled || word.length == 0) return nil;
    const NSInteger rate = MAX(100, MIN(220, self.speechRate));
    const NSInteger pitch = MAX(30, MIN(80, self.pitchBase));
    NSString* key = [TtsService gatewayCacheKeyForWord:word
                                                 voice:self.gatewayVoice
                                                  rate:rate
                                                 pitch:pitch];
    return [self.directory stringByAppendingPathComponent:
                               [key stringByAppendingString:@".wav"]];
}

- (nullable NSString*)prepareWord:(NSString*)word error:(NSError**)error {
    if (word.length == 0) {
        if (error) *error = ttsError(@"词语为空");
        return nil;
    }

    const NSInteger rate = MAX(100, MIN(220, self.speechRate));
    const NSInteger pitch = MAX(30, MIN(80, self.pitchBase));
    NSFileManager* fm = [NSFileManager defaultManager];

    // Optional LAN gateway clips come first: the gateway is the preferred
    // source when the parent has enabled it. A cache miss triggers one live
    // synthesis (network on the LAN); failures fall through to the offline
    // EdgeTTS/local path below.
    if (self.gatewayEnabled) {
        NSString* gatewayPath = [self gatewayCachedPathForWord:word];
        if (gatewayPath && [fm fileExistsAtPath:gatewayPath]) {
            return gatewayPath;
        }
        if ([self fetchGatewayWord:word force:NO error:nil] && gatewayPath &&
            [fm fileExistsAtPath:gatewayPath]) {
            return gatewayPath;
        }
    }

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

- (BOOL)fetchGatewayWord:(NSString*)word force:(BOOL)force error:(NSError**)error {
    if (word.length == 0) {
        if (error) *error = ttsError(@"词语为空");
        return NO;
    }
    if (!self.gatewayEnabled) {
        if (error) *error = ttsError(@"局域网语音网关未启用");
        return NO;
    }
    NSString* base = normalizedGatewayBase(self.gatewayBaseURL);
    if (base.length == 0) {
        if (error) *error = ttsError(@"局域网语音网关地址无效");
        return NO;
    }

    NSFileManager* fm = [NSFileManager defaultManager];
    NSString* wavPath = [self gatewayCachedPathForWord:word];
    if (wavPath.length == 0) {
        if (error) *error = ttsError(@"无法确定语音缓存路径");
        return NO;
    }
    if (!force && [fm fileExistsAtPath:wavPath]) return YES;

    @synchronized (self) {
        BOOL coolingDown = self.gatewayCooldownUntil &&
            [self.gatewayCooldownUntil timeIntervalSinceNow] > 0;
        if (coolingDown &&
            ![self.gatewayCooldownBaseURL isEqualToString:base]) {
            // The address changed (DHCP renewal / manual edit): retry now.
            self.gatewayCooldownUntil = nil;
            self.gatewayCooldownBaseURL = nil;
            coolingDown = NO;
        }
        if (!force && coolingDown) {
            if (error) *error = ttsError(@"局域网语音服务暂时不可用，稍后自动重试");
            return NO;
        }
    }

    const NSInteger rate = MAX(100, MIN(220, self.speechRate));
    // The IndexTTS worker currently ignores `speed` and only applies
    // `duration_factor` (>1 slows). Keep speed neutral so a future worker
    // fix cannot double-apply the pacing.
    const double durationFactor = [TtsService gatewayDurationFactorForRate:rate];
    NSDictionary* body = @{
        @"text": [word stringByAppendingString:@"。"],
        @"voice": YWDNormalizedGatewayVoice(self.gatewayVoice),
        @"speed": @1.0,
        @"duration_factor": @(durationFactor),
        @"lang": @"ZH",
        @"cache": @YES,
    };
    NSError* jsonError = nil;
    NSData* payload = [NSJSONSerialization dataWithJSONObject:body options:0 error:&jsonError];
    if (!payload) {
        if (error) *error = jsonError ?: ttsError(@"无法构建语音请求");
        return NO;
    }

    NSInteger status = 0;
    NSError* netError = nil;
    NSData* audio = syncHTTP([base stringByAppendingString:@"/tts"],
                             @"POST", payload, self.gatewayTimeout, &status, &netError);
    if (!audio) {
        if (error) *error = netError ?: ttsError(@"无法连接局域网语音服务");
        @synchronized (self) {
            self.gatewayCooldownUntil = [NSDate dateWithTimeIntervalSinceNow:60.0];
            self.gatewayCooldownBaseURL = base;
        }
        return NO;
    }
    if (status != 200) {
        if (error) {
            *error = ttsError([NSString stringWithFormat:@"局域网语音服务返回 %@",
                                                         gatewayErrorMessage(audio, status)]);
        }
        @synchronized (self) {
            self.gatewayCooldownUntil = [NSDate dateWithTimeIntervalSinceNow:60.0];
            self.gatewayCooldownBaseURL = base;
        }
        return NO;
    }
    if (!looksLikeWav(audio)) {
        if (error) *error = ttsError(@"局域网语音服务返回的不是 WAV 音频");
        @synchronized (self) {
            self.gatewayCooldownUntil = [NSDate dateWithTimeIntervalSinceNow:60.0];
            self.gatewayCooldownBaseURL = base;
        }
        return NO;
    }

    [fm createDirectoryAtPath:self.directory
  withIntermediateDirectories:YES
                   attributes:nil
                        error:nil];
    NSError* writeError = nil;
    if (![audio writeToFile:wavPath options:NSDataWritingAtomic error:&writeError]) {
        if (error) *error = writeError ?: ttsError(@"无法写入语音缓存");
        return NO;
    }
    @synchronized (self) {
        self.gatewayCooldownUntil = nil;
        self.gatewayCooldownBaseURL = nil;
    }
    return YES;
}

- (BOOL)probeGatewayWithSummary:(NSString**)summary error:(NSError**)error {
    NSString* base = normalizedGatewayBase(self.gatewayBaseURL);
    if (base.length == 0) {
        if (error) *error = ttsError(@"请先填写局域网语音网关地址");
        return NO;
    }

    NSInteger status = 0;
    NSError* netError = nil;
    NSData* healthData = syncHTTP([base stringByAppendingString:@"/health"],
                                  @"GET", nil, 5.0, &status, &netError);
    if (!healthData) {
        if (error) *error = netError ?: ttsError(@"无法连接局域网语音服务");
        return NO;
    }
    if (status != 200) {
        if (error) {
            *error = ttsError([NSString stringWithFormat:@"服务返回 %@",
                                                         gatewayErrorMessage(healthData, status)]);
        }
        return NO;
    }
    id healthJSON = [NSJSONSerialization JSONObjectWithData:healthData options:0 error:nil];
    if (![healthJSON isKindOfClass:[NSDictionary class]]) {
        if (error) *error = ttsError(@"服务返回的 /health 不是 JSON");
        return NO;
    }
    NSDictionary* health = (NSDictionary*)healthJSON;
    if (![health[@"ok"] boolValue]) {
        if (error) *error = ttsError(@"服务报告异常（ok=false）");
        return NO;
    }

    NSMutableArray<NSString*>* engines = [NSMutableArray array];
    id engineDict = health[@"engines"];
    if ([engineDict isKindOfClass:[NSDictionary class]]) {
        for (NSString* name in ((NSDictionary*)engineDict).allKeys) {
            id info = ((NSDictionary*)engineDict)[name];
            if ([info isKindOfClass:[NSDictionary class]] && [info[@"available"] boolValue]) {
                [engines addObject:name];
            }
        }
    }
    [engines sortUsingSelector:@selector(compare:)];

    NSInteger voiceCount = 0;
    NSInteger voiceEnabled = 0;
    NSData* voicesData = syncHTTP([base stringByAppendingString:@"/voices"],
                                  @"GET", nil, 5.0, &status, &netError);
    if (voicesData && status == 200) {
        id voicesJSON = [NSJSONSerialization JSONObjectWithData:voicesData options:0 error:nil];
        id voices = [voicesJSON isKindOfClass:[NSDictionary class]]
                        ? ((NSDictionary*)voicesJSON)[@"voices"]
                        : nil;
        if ([voices isKindOfClass:[NSArray class]]) {
            voiceCount = (NSInteger)[(NSArray*)voices count];
            for (id item in (NSArray*)voices) {
                if ([item isKindOfClass:[NSDictionary class]] &&
                    [item[@"enabled"] boolValue]) {
                    ++voiceEnabled;
                }
            }
        }
    }

    @synchronized (self) {
        self.gatewayCooldownUntil = nil;
        self.gatewayCooldownBaseURL = nil;
    }
    NSString* detail = [NSString stringWithFormat:@"服务正常 · 可用引擎：%@",
                                 engines.count ? [engines componentsJoinedByString:@"/"] : @"无"];
    if (voiceCount > 0) {
        detail = [detail stringByAppendingFormat:@" · 音色 %ld/%ld 可用",
                                               (long)voiceEnabled, (long)voiceCount];
    }
    if (summary) *summary = detail;
    return YES;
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
