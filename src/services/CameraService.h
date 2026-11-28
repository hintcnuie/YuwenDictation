#pragma once

#import <Foundation/Foundation.h>

@interface CameraDevice : NSObject
@property (nonatomic) NSInteger index;
@property (nonatomic, copy) NSString* name;
@end

@interface CameraService : NSObject

- (NSArray<CameraDevice*>*)listDevices;
- (BOOL)captureWithDeviceIndex:(NSInteger)index
                        toPath:(NSString*)path
                         error:(NSError**)error;

@end
