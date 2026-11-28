#pragma once

#import <Foundation/Foundation.h>

#include "Models.h"

@interface WordBookLoader : NSObject

+ (BOOL)loadBook:(WordBook&)book
         dataDir:(NSString*)dataDir
           error:(NSError**)error;

@end
