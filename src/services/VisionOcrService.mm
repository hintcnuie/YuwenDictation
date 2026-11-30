#import "VisionOcrService.h"

#import <ImageIO/ImageIO.h>
#import <Vision/Vision.h>

#include <algorithm>
#include <cmath>

namespace {

NSError* ocrError(NSString* message) {
    return [NSError errorWithDomain:@"YWDVision"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

bool isHeaderLine(const std::string& norm) {
    if (norm.empty()) return true;
    if (norm.size() > 24) return true;
    NSArray<NSString*>* needles = @[@"听写纸", @"汉字探险", @"姓名", @"日期", @"关卡", @"能量"];
    NSString* s = [NSString stringWithUTF8String:norm.c_str()] ?: @"";
    for (NSString* n in needles) {
        if ([s containsString:n]) return true;
    }
    return false;
}

}  // namespace

@implementation VisionOcrService

- (std::vector<OcrLine>)recognizeLinesAtPath:(NSString*)path
                                       error:(NSError**)error {
    std::vector<OcrLine> raw;
    if (path.length == 0) {
        if (error) *error = ocrError(@"图片路径为空");
        return raw;
    }
    NSURL* url = [NSURL fileURLWithPath:path];
    CGImageSourceRef source = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!source) {
        if (error) *error = ocrError(@"无法读取图片");
        return raw;
    }
    NSDictionary* properties = CFBridgingRelease(
        CGImageSourceCopyPropertiesAtIndex(source, 0, NULL));
    CGImagePropertyOrientation orientation = kCGImagePropertyOrientationUp;
    NSNumber* orientationNumber =
        properties[(__bridge NSString*)kCGImagePropertyOrientation];
    if (orientationNumber) {
        const unsigned value = orientationNumber.unsignedIntValue;
        if (value >= kCGImagePropertyOrientationUp && value <= 8) {
            orientation = (CGImagePropertyOrientation)value;
        }
    }
    CGImageRef image = CGImageSourceCreateImageAtIndex(source, 0, NULL);
    CFRelease(source);
    if (!image) {
        if (error) *error = ocrError(@"无法解码图片");
        return raw;
    }

    VNRecognizeTextRequest* request = [[VNRecognizeTextRequest alloc] init];
    request.recognitionLevel = VNRequestTextRecognitionLevelAccurate;
    request.recognitionLanguages = @[@"zh-Hans"];
    request.usesLanguageCorrection = YES;

    VNImageRequestHandler* handler =
        [[VNImageRequestHandler alloc] initWithCGImage:image
                                           orientation:orientation
                                               options:@{}];
    NSError* performError = nil;
    BOOL ok = [handler performRequests:@[request] error:&performError];
    CGImageRelease(image);
    if (!ok) {
        if (error) *error = performError ?: ocrError(@"OCR 失败");
        return {};
    }

    for (VNRecognizedTextObservation* obs in request.results) {
        VNRecognizedText* candidate = [[obs topCandidates:1] firstObject];
        if (!candidate || candidate.string.length == 0) continue;
        OcrLine line;
        const char* utf8 = candidate.string.UTF8String;
        line.text = utf8 ? utf8 : "";
        line.confidence = candidate.confidence;
        CGRect box = obs.boundingBox;
        line.x = box.origin.x;
        line.y = box.origin.y;
        line.w = box.size.width;
        line.h = box.size.height;
        raw.push_back(std::move(line));
    }

    // Sort top-to-bottom (Vision origin is bottom-left).
    std::sort(raw.begin(), raw.end(), [](const OcrLine& a, const OcrLine& b) {
        return (a.y + a.h) > (b.y + b.h);
    });

    // Group observations on the same visual line.
    std::vector<std::vector<OcrLine>> groups;
    for (const auto& line : raw) {
        const double center = line.y + line.h / 2.0;
        bool placed = false;
        for (auto& group : groups) {
            const double gc = group.front().y + group.front().h / 2.0;
            if (std::fabs(center - gc) < 0.025) {
                group.push_back(line);
                placed = true;
                break;
            }
        }
        if (!placed) {
            groups.push_back({line});
        }
    }

    std::vector<OcrLine> out;
    for (auto& group : groups) {
        std::sort(group.begin(), group.end(), [](const OcrLine& a, const OcrLine& b) {
            return a.x < b.x;
        });
        OcrLine merged;
        merged.confidence = 0.0f;
        merged.x = group.front().x;
        merged.y = group.front().y;
        double right = group.front().x + group.front().w;
        double top = group.front().y + group.front().h;
        for (const auto& line : group) {
            merged.text += line.text;
            merged.confidence += line.confidence;
            right = std::max(right, line.x + line.w);
            top = std::max(top, line.y + line.h);
        }
        merged.confidence /= static_cast<float>(group.size());
        merged.w = right - merged.x;
        merged.h = top - merged.y;

        const std::string norm = normalizeForMatch(merged.text);
        if (isHeaderLine(norm)) continue;
        out.push_back(std::move(merged));
    }
    return out;
}

@end
