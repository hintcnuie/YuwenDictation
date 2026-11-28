#import "PinyinService.h"

#import <CoreFoundation/CoreFoundation.h>

NSString* YWDPinyinForWord(NSString* word) {
    if (word.length == 0) return @"";
    NSMutableString* pinyin = [word mutableCopy];
    CFStringTransform((__bridge CFMutableStringRef)pinyin,
                      NULL,
                      kCFStringTransformMandarinLatin,
                      false);

    NSArray<NSString*>* parts = [pinyin componentsSeparatedByCharactersInSet:
                                              [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray<NSString*>* filtered = [NSMutableArray array];
    for (NSString* part in parts) {
        if (part.length > 0) [filtered addObject:part];
    }
    return [filtered componentsJoinedByString:@" "];
}
