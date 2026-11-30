#pragma once

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

// Photo orientation normalization for camera captures.
//
// iPhone Continuity Camera / ffmpeg avfoundation can deliver landscape frames
// whose pixels are rotated 90° even when the phone faces the paper straight.
// The JPEG has no EXIF orientation, so the preview and Vision OCR both see a
// sideways sheet. PhotoService detects the upright orientation with Vision
// (the rotation that yields the most readable text) and physically rotates the
// full-resolution JPEG, leaving no orientation tag for other tools to ignore.
@interface PhotoService : NSObject

// Number of clockwise quarter turns (0...3) needed to make the image upright.
// Returns 0 when no orientation is confidently better than the original.
+ (NSInteger)detectClockwiseTurnsForImageAtPath:(NSString*)path;

// Rotates the file in place when needed. appliedTurns receives the rotation
// that was written (0 when the file was already upright and untouched).
+ (BOOL)normalizeOrientationAtPath:(NSString*)path
                      appliedTurns:(NSInteger*)appliedTurns
                             error:(NSError**)error;

// Manually rotates the file in place (used by the photo page fallback when
// auto-detection cannot decide, e.g. a blank or heavily cropped sheet).
+ (BOOL)rotateImageAtPath:(NSString*)path
           clockwiseTurns:(NSInteger)turns
                    error:(NSError**)error;

// Exposed for self-tests and future manual rotation controls.
+ (CGImageRef)newRotatedImage:(CGImageRef)image
               clockwiseTurns:(NSInteger)turns CF_RETURNS_RETAINED;

@end
