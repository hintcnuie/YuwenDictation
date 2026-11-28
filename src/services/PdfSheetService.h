#pragma once

#import <Foundation/Foundation.h>

@interface PdfSheetService : NSObject

- (nullable NSString*)generateSheetForTitle:(NSString*)title
                                   subtitle:(NSString*)subtitle
                                  wordCount:(NSInteger)wordCount
                                toDirectory:(NSString*)directory
                                      error:(NSError**)error;

@end
