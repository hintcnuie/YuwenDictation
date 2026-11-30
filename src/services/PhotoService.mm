#import "PhotoService.h"

#import <ImageIO/ImageIO.h>
#import <Vision/Vision.h>

#include <algorithm>
#include <cmath>

namespace {

NSError* photoError(NSString* message) {
    return [NSError errorWithDomain:@"YWDPhoto"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

// Decodes the first frame with the EXIF orientation applied. maxPixelSize
// caps the long edge (use the source size for a full-resolution rewrite).
CGImageRef createOrientedImage(NSString* path,
                               NSInteger maxPixelSize,
                               CGFloat* exifOrientation) {
    NSURL* url = [NSURL fileURLWithPath:path];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) return NULL;

    NSDictionary* props = CFBridgingRelease(
        CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    if (exifOrientation) {
        NSNumber* orientation = props[(__bridge NSString*)kCGImagePropertyOrientation];
        double value = orientation ? orientation.doubleValue : 1.0;
        if (value < 1.0 || value > 8.0) value = 1.0;
        *exifOrientation = value;
    }

    NSDictionary* options = @{
        (__bridge NSString*)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
        (__bridge NSString*)kCGImageSourceCreateThumbnailWithTransform: @YES,
        (__bridge NSString*)kCGImageSourceThumbnailMaxPixelSize:
            @(MAX((NSInteger)1, maxPixelSize)),
    };
    CGImageRef image = CGImageSourceCreateThumbnailAtIndex(
        source, 0, (__bridge CFDictionaryRef)options);
    CFRelease(source);
    return image;
}

NSInteger sourceMaxPixelSize(NSString* path) {
    NSURL* url = [NSURL fileURLWithPath:path];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) return 4096;
    NSDictionary* props = CFBridgingRelease(
        CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    CFRelease(source);
    NSInteger width = [props[(__bridge NSString*)kCGImagePropertyPixelWidth] integerValue];
    NSInteger height = [props[(__bridge NSString*)kCGImagePropertyPixelHeight] integerValue];
    NSInteger longest = MAX(width, height);
    if (longest <= 0) return 4096;
    return MIN(longest, 4096);
}

// Larger is better: recognized printable characters weighted by confidence,
// with horizontal text boxes favored over vertical ones.
double textScoreForImage(CGImageRef image) {
    if (!image) return 0.0;
    VNRecognizeTextRequest* request = [[VNRecognizeTextRequest alloc] init];
    // Fast mode is too weak on short Chinese text; accurate mode makes the
    // four-way orientation comparison reliable (still only on a downscaled
    // copy, so a capture pays this once).
    request.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
    request.recognitionLanguages = @[@"zh-Hans"];
    request.usesLanguageCorrection = YES;

    VNImageRequestHandler* handler =
        [[VNImageRequestHandler alloc] initWithCGImage:image options:@{}];
    if (![handler performRequests:@[request] error:nil]) return 0.0;

    // The printed sheet has known header/footer text. Vision can read text
    // even when it is rotated, so character counts alone cannot tell 90° from
    // 270°; the vertical position of the header/footer can. Reward header
    // keywords near the top and footer keywords near the bottom, and penalize
    // the mirrored placement.
    NSArray<NSString*>* topKeywords = @[
        @"听写纸", @"汉字探险", @"姓名", @"班级", @"课时", @"日期", @"关卡",
        @"请用", @"拍摄", @"正上方",
    ];
    NSArray<NSString*>* bottomKeywords = @[@"方块探险者", @"上册"];

    double score = 0.0;
    for (VNRecognizedTextObservation* observation in request.results) {
        VNRecognizedText* candidate = [[observation topCandidates:1] firstObject];
        if (!candidate || candidate.string.length == 0) continue;
        NSString* trimmed = [candidate.string stringByTrimmingCharactersInSet:
                                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length == 0) continue;
        CGRect box = observation.boundingBox;
        const double horizontal = box.size.width >= box.size.height ? 1.0 : 0.2;
        score += (double)trimmed.length * (0.5 + 0.5 * candidate.confidence) * horizontal;

        const double centerY = box.origin.y + box.size.height / 2.0;
        for (NSString* keyword in topKeywords) {
            if ([trimmed containsString:keyword]) {
                score += centerY >= 0.6 ? 8.0 : -8.0;
            }
        }
        for (NSString* keyword in bottomKeywords) {
            if ([trimmed containsString:keyword]) {
                score += centerY <= 0.4 ? 8.0 : -8.0;
            }
        }
    }
    return score;
}

BOOL writeJPEG(CGImageRef image, NSString* path, NSError** error) {
    NSURL* url = [NSURL fileURLWithPath:path];
    CGImageDestinationRef destination = CGImageDestinationCreateWithURL(
        (__bridge CFURLRef)url, CFSTR("public.jpeg"), 1, NULL);
    if (!destination) {
        if (error) *error = photoError(@"无法创建 JPEG 输出");
        return NO;
    }
    NSDictionary* options = @{
        (__bridge NSString*)kCGImageDestinationLossyCompressionQuality: @0.92,
    };
    CGImageDestinationAddImage(destination, image,
                               (__bridge CFDictionaryRef)options);
    BOOL ok = CGImageDestinationFinalize(destination);
    CFRelease(destination);
    if (!ok && error) *error = photoError(@"无法写入 JPEG");
    return ok;
}

BOOL writeJPEGAndReplace(CGImageRef image, NSString* path, NSError** error) {
    NSString* temporaryPath = [path stringByAppendingString:@".orientation.jpg"];
    if (!writeJPEG(image, temporaryPath, error)) return NO;

    NSFileManager* fm = [NSFileManager defaultManager];
    NSError* replaceError = nil;
    BOOL replaced = [fm replaceItemAtURL:[NSURL fileURLWithPath:path]
                           withItemAtURL:[NSURL fileURLWithPath:temporaryPath]
                          backupItemName:nil
                                 options:0
                        resultingItemURL:nil
                                   error:&replaceError];
    if (!replaced) {
        [fm removeItemAtPath:temporaryPath error:nil];
        if (error) *error = replaceError ?: photoError(@"无法替换原照片");
    }
    return replaced;
}

}  // namespace

@implementation PhotoService

+ (CGImageRef)newRotatedImage:(CGImageRef)image clockwiseTurns:(NSInteger)turns {
    if (!image) return NULL;
    turns = ((turns % 4) + 4) % 4;
    if (turns == 0) return CGImageRetain(image);

    const size_t width = CGImageGetWidth(image);
    const size_t height = CGImageGetHeight(image);
    const BOOL swap = (turns % 2) == 1;
    const size_t outWidth = swap ? height : width;
    const size_t outHeight = swap ? width : height;

    CGColorSpaceRef colorSpace = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    if (!colorSpace) colorSpace = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(
        NULL, outWidth, outHeight, 8, 0, colorSpace,
        kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(colorSpace);
    if (!context) return NULL;

    CGContextSetInterpolationQuality(context, kCGInterpolationHigh);
    CGContextSetRGBFillColor(context, 1.0, 1.0, 1.0, 1.0);
    CGContextFillRect(context, CGRectMake(0, 0, outWidth, outHeight));
    switch (turns) {
        case 1:  // 90°
            CGContextTranslateCTM(context, outWidth, 0);
            CGContextRotateCTM(context, M_PI_2);
            break;
        case 2:  // 180°
            CGContextTranslateCTM(context, outWidth, outHeight);
            CGContextRotateCTM(context, M_PI);
            break;
        case 3:  // 270°
            CGContextTranslateCTM(context, 0, outHeight);
            CGContextRotateCTM(context, -M_PI_2);
            break;
        default:
            break;
    }
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);

    CGImageRef rotated = CGBitmapContextCreateImage(context);
    CGContextRelease(context);
    return rotated;
}

+ (NSInteger)detectClockwiseTurnsForImageAtPath:(NSString*)path {
    if (path.length == 0) return 0;
    CGImageRef small = createOrientedImage(path, 1000, NULL);
    if (!small) return 0;

    double scores[4] = {0.0, 0.0, 0.0, 0.0};
    for (NSInteger turns = 0; turns < 4; ++turns) {
        CGImageRef candidate = [self newRotatedImage:small clockwiseTurns:turns];
        scores[turns] = textScoreForImage(candidate);
        if (candidate) CGImageRelease(candidate);
    }
    CGImageRelease(small);

    NSInteger best = 0;
    for (NSInteger turns = 1; turns < 4; ++turns) {
        if (scores[turns] > scores[best]) best = turns;
    }
    double second = 0.0;
    for (NSInteger turns = 0; turns < 4; ++turns) {
        if (turns != best && scores[turns] > second) second = scores[turns];
    }
    NSLog(@"photo orientation scores: %.1f / %.1f / %.1f / %.1f (best=%ld)",
          scores[0], scores[1], scores[2], scores[3], (long)best);
    if (scores[best] < 4.0 || scores[best] < second * 1.2) return 0;
    return best;
}

+ (BOOL)normalizeOrientationAtPath:(NSString*)path
                      appliedTurns:(NSInteger*)appliedTurns
                             error:(NSError**)error {
    if (appliedTurns) *appliedTurns = 0;
    if (path.length == 0) {
        if (error) *error = photoError(@"图片路径为空");
        return NO;
    }

    CGFloat exifOrientation = 1.0;
    const NSInteger fullSize = sourceMaxPixelSize(path);
    CGImageRef oriented = createOrientedImage(path, fullSize, &exifOrientation);
    if (!oriented) {
        if (error) *error = photoError(@"无法读取图片");
        return NO;
    }

    const NSInteger turns = [self detectClockwiseTurnsForImageAtPath:path];
    const BOOL exifNeedsRewrite = exifOrientation != 1.0;
    if (turns % 4 == 0 && !exifNeedsRewrite) {
        CGImageRelease(oriented);
        return YES;
    }

    CGImageRef rotated = [self newRotatedImage:oriented clockwiseTurns:turns];
    CGImageRelease(oriented);
    if (!rotated) {
        if (error) *error = photoError(@"无法旋转图片");
        return NO;
    }

    BOOL replaced = writeJPEGAndReplace(rotated, path, error);
    CGImageRelease(rotated);
    if (!replaced) return NO;
    if (appliedTurns) *appliedTurns = turns;
    return YES;
}

+ (BOOL)rotateImageAtPath:(NSString*)path
           clockwiseTurns:(NSInteger)turns
                    error:(NSError**)error {
    turns = ((turns % 4) + 4) % 4;
    if (turns == 0) return YES;
    if (path.length == 0) {
        if (error) *error = photoError(@"图片路径为空");
        return NO;
    }

    CGImageRef oriented = createOrientedImage(path, sourceMaxPixelSize(path), NULL);
    if (!oriented) {
        if (error) *error = photoError(@"无法读取图片");
        return NO;
    }
    CGImageRef rotated = [self newRotatedImage:oriented clockwiseTurns:turns];
    CGImageRelease(oriented);
    if (!rotated) {
        if (error) *error = photoError(@"无法旋转图片");
        return NO;
    }
    BOOL replaced = writeJPEGAndReplace(rotated, path, error);
    CGImageRelease(rotated);
    return replaced;
}

@end
