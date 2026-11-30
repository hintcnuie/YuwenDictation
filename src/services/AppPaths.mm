#import "AppPaths.h"

#ifndef YWD_SOURCE_DIR
#define YWD_SOURCE_DIR "."
#endif

NSString* YWDAppSupportDirectory(void) {
    static NSString* dir;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray<NSString*>* paths = NSSearchPathForDirectoriesInDomains(
            NSApplicationSupportDirectory, NSUserDomainMask, YES);
        NSString* base = paths.firstObject ?: NSTemporaryDirectory();
        dir = [base stringByAppendingPathComponent:@"YuwenDictation"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
    });
    return dir;
}

NSString* YWDDataDirectory(void) {
    NSString* env = NSProcessInfo.processInfo.environment[@"YWD_DATA_DIR"];
    if (env.length > 0) {
        return env;
    }
    NSString* bundled = [[NSBundle mainBundle] pathForResource:@"data" ofType:nil];
    if (bundled.length > 0) {
        return bundled;
    }
    return [NSString stringWithUTF8String:YWD_SOURCE_DIR "/data"];
}

NSString* YWDAssetsDirectory(void) {
    NSString* bundled = [[NSBundle mainBundle] pathForResource:@"assets" ofType:nil];
    if (bundled.length > 0) {
        return bundled;
    }
    return [NSString stringWithUTF8String:YWD_SOURCE_DIR "/assets"];
}

NSString* YWDImagesDirectory(void) {
    NSString* bundled = [[NSBundle mainBundle] pathForResource:@"images" ofType:nil];
    if (bundled.length > 0) {
        return bundled;
    }
    return [NSString stringWithUTF8String:YWD_SOURCE_DIR "/images"];
}

NSString* YWDScriptsDirectory(void) {
    NSString* bundled = [[NSBundle mainBundle] pathForResource:@"scripts" ofType:nil];
    if (bundled.length > 0) {
        return bundled;
    }
    return [NSString stringWithUTF8String:YWD_SOURCE_DIR "/scripts"];
}

NSString* YWDEnsureSubdirectory(NSString* name) {
    NSString* path = [YWDAppSupportDirectory() stringByAppendingPathComponent:name];
    [[NSFileManager defaultManager] createDirectoryAtPath:path
                              withIntermediateDirectories:YES
                                               attributes:nil
                                                    error:nil];
    return path;
}
