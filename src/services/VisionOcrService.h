#pragma once

#import <Foundation/Foundation.h>

#include <vector>

#include "MatchEngine.h"

@interface VisionOcrService : NSObject

// Returns recognized text lines sorted top-to-bottom, with confidence and
// normalized bounding boxes (Vision coordinate space, origin bottom-left).
- (std::vector<OcrLine>)recognizeLinesAtPath:(NSString*)path
                                       error:(NSError**)error;

@end
