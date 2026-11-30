#pragma once

#import <Foundation/Foundation.h>

// Tone-marked Mandarin pinyin, e.g. "qí guān". Uses the system
// CFStringTransform (no network, no extra dependency).
NSString* YWDPinyinForWord(NSString* word);
