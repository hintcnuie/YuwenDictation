#import "CameraService.h"

@implementation CameraDevice
@end

namespace {

NSString* ffmpegPath() {
    NSArray<NSString*>* candidates = @[
        @"/usr/local/bin/ffmpeg",
        @"/opt/homebrew/bin/ffmpeg",
        @"/usr/bin/ffmpeg",
    ];
    for (NSString* p in candidates) {
        if ([[NSFileManager defaultManager] isExecutableFileAtPath:p]) {
            return p;
        }
    }
    return nil;
}

NSError* cameraError(NSString* message) {
    return [NSError errorWithDomain:@"YWDCamera"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

}  // namespace

@implementation CameraService

- (NSArray<CameraDevice*>*)listDevices {
    NSString* ffmpeg = ffmpegPath();
    if (!ffmpeg) return @[];

    NSTask* task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:ffmpeg];
    task.arguments = @[@"-f", @"avfoundation", @"-list_devices", @"true", @"-i", @""];
    NSPipe* pipe = [NSPipe pipe];
    task.standardError = pipe;
    task.standardOutput = pipe;
    NSError* error = nil;
    if (![task launchAndReturnError:&error]) {
        return @[];
    }
    [task waitUntilExit];
    NSData* data = [pipe.fileHandleForReading readDataToEndOfFile];
    NSString* output = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";

    NSMutableArray<CameraDevice*>* devices = [NSMutableArray array];
    NSRegularExpression* re = [NSRegularExpression
        regularExpressionWithPattern:@"\\[(\\d+)\\]\\s+(.+)$"
                             options:0
                               error:nil];
    BOOL inVideo = NO;
    for (NSString* rawLine in [output componentsSeparatedByString:@"\n"]) {
        NSString* line = [rawLine stringByTrimmingCharactersInSet:
                                       [NSCharacterSet whitespaceCharacterSet]];
        if ([line containsString:@"AVFoundation video devices:"]) {
            inVideo = YES;
            continue;
        }
        if ([line containsString:@"AVFoundation audio devices:"]) {
            inVideo = NO;
            continue;
        }
        if (!inVideo) continue;
        NSTextCheckingResult* match = [re firstMatchInString:line
                                                     options:0
                                                       range:NSMakeRange(0, line.length)];
        if (!match) continue;
        NSString* idx = [line substringWithRange:[match rangeAtIndex:1]];
        NSString* name = [line substringWithRange:[match rangeAtIndex:2]];
        CameraDevice* d = [[CameraDevice alloc] init];
        d.index = idx.integerValue;
        d.name = [name stringByTrimmingCharactersInSet:
                           [NSCharacterSet whitespaceCharacterSet]];
        if (d.name.length > 0 && ![d.name containsString:@"Capture screen"]) {
            [devices addObject:d];
        }
    }
    return devices;
}

- (BOOL)captureWithDeviceIndex:(NSInteger)index
                        toPath:(NSString*)path
                         error:(NSError**)error {
    NSString* ffmpeg = ffmpegPath();
    if (!ffmpeg) {
        if (error) *error = cameraError(@"未找到 ffmpeg，无法调用摄像头");
        return NO;
    }
    NSString* dir = [path stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];

    NSTask* task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:ffmpeg];
    task.arguments = @[
        @"-hide_banner", @"-loglevel", @"error",
        @"-f", @"avfoundation", @"-framerate", @"30",
        @"-i", [NSString stringWithFormat:@"%ld:none", (long)index],
        @"-frames:v", @"1", @"-q:v", @"2", @"-y", path,
    ];
    NSPipe* pipe = [NSPipe pipe];
    task.standardError = pipe;
    task.standardOutput = pipe;
    NSError* launchError = nil;
    if (![task launchAndReturnError:&launchError]) {
        if (error) *error = launchError ?: cameraError(@"无法启动摄像头");
        return NO;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        if (task.isRunning) {
            [task terminate];
        }
    });
    [task waitUntilExit];
    NSData* data = [pipe.fileHandleForReading readDataToEndOfFile];
    NSString* msg = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"";
    if (task.terminationStatus != 0 ||
        ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        if (error) {
            *error = cameraError(msg.length ? msg : @"拍照失败（可能是摄像头权限或设备占用）");
        }
        return NO;
    }
    return YES;
}

@end
