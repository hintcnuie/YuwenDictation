#import "ProgressStore.h"

namespace {

std::string toStd(NSString* s) {
    if (s == nil) return {};
    const char* utf8 = [s UTF8String];
    return utf8 ? std::string(utf8) : std::string();
}

NSString* toNS(const std::string& s) {
    return [NSString stringWithUTF8String:s.c_str()] ?: @"";
}

int intValue(NSDictionary* d, NSString* key, int fallback = 0) {
    id v = d[key];
    return [v isKindOfClass:[NSNumber class]] ? [v intValue] : fallback;
}

double doubleValue(NSDictionary* d, NSString* key, double fallback = 0.0) {
    id v = d[key];
    return [v isKindOfClass:[NSNumber class]] ? [v doubleValue] : fallback;
}

}  // namespace

@implementation ProgressStore

- (instancetype)initWithDirectory:(NSString*)directory {
    self = [super init];
    if (self) {
        [[NSFileManager defaultManager] createDirectoryAtPath:directory
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:nil];
        _filePath = [directory stringByAppendingPathComponent:@"progress.json"];
    }
    return self;
}

- (GameProfile)loadProfile {
    GameProfile profile;
    NSData* data = [NSData dataWithContentsOfFile:self.filePath];
    if (!data) return profile;
    id root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![root isKindOfClass:[NSDictionary class]]) return profile;
    NSDictionary* dict = (NSDictionary*)root;

    profile.xp = intValue(dict, @"xp");
    profile.coins = intValue(dict, @"coins");

    NSDictionary* stars = dict[@"stars"];
    if ([stars isKindOfClass:[NSDictionary class]]) {
        for (NSString* key in stars) {
            id v = stars[key];
            if ([v isKindOfClass:[NSNumber class]]) {
                profile.stars[toStd(key)] = [v intValue];
            }
        }
    }

    NSDictionary* best = dict[@"bestAccuracy"];
    if ([best isKindOfClass:[NSDictionary class]]) {
        for (NSString* key in best) {
            id v = best[key];
            if ([v isKindOfClass:[NSNumber class]]) {
                profile.bestAccuracy[toStd(key)] = [v doubleValue];
            }
        }
    }

    NSDictionary* words = dict[@"words"];
    if ([words isKindOfClass:[NSDictionary class]]) {
        for (NSString* key in words) {
            id w = words[key];
            if (![w isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary* wd = (NSDictionary*)w;
            WordStat stat;
            stat.attempts = intValue(wd, @"attempts");
            stat.correct = intValue(wd, @"correct");
            stat.wrong = intValue(wd, @"wrong");
            stat.box = intValue(wd, @"box", 1);
            stat.nextReviewDay = intValue(wd, @"nextReviewDay");
            profile.words[toStd(key)] = stat;
        }
    }

    NSArray* sessions = dict[@"sessions"];
    if ([sessions isKindOfClass:[NSArray class]]) {
        for (id item in sessions) {
            if (![item isKindOfClass:[NSDictionary class]]) continue;
            NSDictionary* sd = (NSDictionary*)item;
            SessionRecord r;
            r.levelId = toStd(sd[@"levelId"]);
            r.date = toStd(sd[@"date"]);
            r.total = intValue(sd, @"total");
            r.correct = intValue(sd, @"correct");
            r.wrong = intValue(sd, @"wrong");
            r.unclear = intValue(sd, @"unclear");
            r.stars = intValue(sd, @"stars");
            profile.sessions.push_back(r);
        }
    }
    return profile;
}

- (void)saveProfile:(const GameProfile&)profile {
    NSMutableDictionary* root = [NSMutableDictionary dictionary];
    root[@"version"] = @1;
    root[@"xp"] = @(profile.xp);
    root[@"coins"] = @(profile.coins);

    NSMutableDictionary* stars = [NSMutableDictionary dictionary];
    for (const auto& [key, value] : profile.stars) {
        stars[toNS(key)] = @(value);
    }
    root[@"stars"] = stars;

    NSMutableDictionary* best = [NSMutableDictionary dictionary];
    for (const auto& [key, value] : profile.bestAccuracy) {
        best[toNS(key)] = @(value);
    }
    root[@"bestAccuracy"] = best;

    NSMutableDictionary* words = [NSMutableDictionary dictionary];
    for (const auto& [key, value] : profile.words) {
        words[toNS(key)] = @{
            @"attempts": @(value.attempts),
            @"correct": @(value.correct),
            @"wrong": @(value.wrong),
            @"box": @(value.box),
            @"nextReviewDay": @(value.nextReviewDay),
        };
    }
    root[@"words"] = words;

    NSMutableArray* sessions = [NSMutableArray array];
    for (const auto& r : profile.sessions) {
        [sessions addObject:@{
            @"levelId": toNS(r.levelId),
            @"date": toNS(r.date),
            @"total": @(r.total),
            @"correct": @(r.correct),
            @"wrong": @(r.wrong),
            @"unclear": @(r.unclear),
            @"stars": @(r.stars),
        }];
    }
    root[@"sessions"] = sessions;

    NSError* error = nil;
    NSData* data = [NSJSONSerialization dataWithJSONObject:root
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:&error];
    if (data) {
        [data writeToFile:self.filePath atomically:YES];
    }
}

@end
