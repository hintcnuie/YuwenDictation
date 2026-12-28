#import <AppKit/AppKit.h>

#include <cmath>
#include <cstdlib>
#include <iostream>
#include <string>
#include <vector>

#include "Leitner.h"
#include "MatchEngine.h"
#include "ScoreRules.h"
#include "WordBookLoader.h"
#import "AppPaths.h"
#import "CameraService.h"
#import "PdfSheetService.h"
#import "PhotoService.h"
#import "PinyinService.h"
#import "ProgressStore.h"
#import "SettingsStore.h"
#import "TtsService.h"
#import "VoiceProfiles.h"
#import "VisionOcrService.h"

namespace {

int failures = 0;

void check(bool cond, const std::string& name) {
    if (cond) {
        std::cout << "ok: " << name << "\n";
    } else {
        ++failures;
        std::cerr << "FAIL: " << name << "\n";
    }
}

OcrLine line(const std::string& text, float confidence = 0.9f) {
    OcrLine l;
    l.text = text;
    l.confidence = confidence;
    return l;
}

void testData() {
    WordBook book;
    NSError* error = nil;
    NSString* dataDir = YWDDataDirectory();
    BOOL ok = [WordBookLoader loadBook:book dataDir:dataDir error:&error];
    check(ok, "data loads");
    if (!ok) {
        std::cerr << "data error: " << (error.localizedDescription.UTF8String ?: "") << "\n";
        return;
    }
    check(book.units.size() == 8, "data has 8 units");
    std::size_t sections = 0;
    for (const auto& u : book.units) sections += u.sections.size();
    check(sections == 21, "data has 21 sections");
    check(book.wordCount() == 220, "data has 220 words");
    check(!book.units.empty() && !book.units[0].sections.empty() &&
              book.units[0].sections[0].displayLabel() == "第1课：观潮",
          "lesson display label includes title");

    const WordMeta* meta = book.metaFor("霎时");
    check(meta != nullptr, "meta found for 霎时");
    if (meta) {
        check(meta->risk == "高", "霎时 is high risk");
        check(!meta->analysis.empty(), "霎时 has analysis");
    }
}

void testMatching() {
    std::vector<std::string> expected = {"奇观", "据说", "人山人海"};
    std::vector<OcrLine> lines = {line("1 奇观"), line("据说"), line("人山人海")};
    auto matches = alignWords(expected, lines);
    check(matches.size() == 3, "match size");
    check(matches[0].status == MatchStatus::Correct, "match exact");
    check(matches[1].status == MatchStatus::Correct, "match second");
    check(matches[2].status == MatchStatus::Correct, "match third");

    auto wrong = alignWords({"奇观"}, {line("奇关")});
    check(!wrong.empty() && wrong[0].status == MatchStatus::Wrong, "match wrong char");

    auto unclear = alignWords({"奇观"}, {line("奇观", 0.05f)});
    check(!unclear.empty() && unclear[0].status == MatchStatus::Unclear,
          "low confidence unclear");

    auto noisy = alignWords({"奇观", "据说"}, {line("汉字探险听写纸"), line("奇观")});
    check(noisy[0].status == MatchStatus::Correct, "noise skipped");
    check(noisy[1].status == MatchStatus::Unclear, "missing second unclear");
}

void testScoring() {
    check(starsFor(10, 10, 0.0) == 3, "stars 100");
    check(starsFor(8, 10, 0.0) == 2, "stars 80");
    check(starsFor(7, 10, 0.0) == 1, "stars 70");
    check(starsFor(8, 10, 0.7) == 3, "stars improvement");
    RoundSummary s;
    s.total = 10;
    s.correct = 10;
    s.maxCombo = 10;
    auto r = computeReward(s, 0.0, false);
    check(r.stars == 3 && r.combo == 5, "reward stars/combo");
    check(r.xp == 285, "reward xp");
}

void testLeitner() {
    auto good = applyReview(true, 1, 100);
    check(good.box == 2 && good.nextReviewDay == 103, "leitner advance");
    auto bad = applyReview(false, 3, 100);
    check(bad.box == 1 && bad.nextReviewDay == 101, "leitner reset");
}

void testProgressStore() {
    NSString* dir = YWDEnsureSubdirectory(@"selftest-progress");
    ProgressStore* store = [[ProgressStore alloc] initWithDirectory:dir];
    GameProfile p;
    p.xp = 42;
    p.coins = 7;
    p.stars["1-0"] = 2;
    p.bestAccuracy["1-0"] = 0.8;
    p.words["奇观"].attempts = 3;
    p.words["奇观"].wrong = 1;
    p.words["奇观"].box = 2;
    p.sessions.push_back({"1-0", "2026-11-29", 10, 8, 1, 1, 2});
    [store saveProfile:p];
    GameProfile q = [store loadProfile];
    check(q.xp == 42, "progress xp round-trip");
    check(q.coins == 7, "progress coins round-trip");
    check(q.stars["1-0"] == 2, "progress stars round-trip");
    check(q.words["奇观"].wrong == 1, "progress word stats round-trip");
    check(q.sessions.size() == 1 && q.sessions[0].correct == 8, "progress session round-trip");
}

void testTts() {
    NSString* dir = YWDEnsureSubdirectory(@"selftest-tts");
    TtsService* tts = [[TtsService alloc] initWithDirectory:dir];
    NSError* error = nil;
    NSString* path = [tts prepareWord:@"奇观" error:&error];
    check(path.length > 0, "tts generates audio");
    if (path.length > 0) {
        NSDictionary* attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
        check([attrs[NSFileSize] longLongValue] > 1000, "tts audio non-trivial");
        std::cout << "tts: " << path.UTF8String << "\n";
    } else {
        std::cerr << "tts error: " << (error.localizedDescription.UTF8String ?: "") << "\n";
    }
}

void testCameras() {
    CameraService* cameras = [[CameraService alloc] init];
    NSArray<CameraDevice*>* devices = [cameras listDevices];
    std::cout << "camera devices: " << devices.count << "\n";
    for (CameraDevice* d in devices) {
        std::cout << "  [" << d.index << "] " << d.name.UTF8String << "\n";
    }
}

void testPhotoSheetPipeline() {
    const NSInteger width = 700;
    const NSInteger height = 900;
    NSBitmapImageRep* rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:width
                      pixelsHigh:height
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    if (!rep) {
        check(false, "photo pipeline bitmap");
        return;
    }
    NSGraphicsContext* ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];
    [[NSColor whiteColor] setFill];
    NSRectFill(NSMakeRect(0, 0, width, height));
    NSDictionary* numAttrs = @{
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:30 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:0.3 alpha:1.0],
    };
    NSDictionary* wordAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:38 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor blackColor],
    };
    [@"汉字探险 · 听写纸" drawAtPoint:NSMakePoint(50, 820)
                       withAttributes:@{NSFontAttributeName: [NSFont boldSystemFontOfSize:24],
                                        NSForegroundColorAttributeName: [NSColor blackColor]}];
    NSArray<NSString*>* words = @[@"奇观", @"据说", @"人山人海"];
    for (NSInteger i = 0; i < (NSInteger)words.count; ++i) {
        const CGFloat y = 700 - i * 90;
        [[NSString stringWithFormat:@"%ld", (long)(i + 1)] drawAtPoint:NSMakePoint(50, y)
                                                        withAttributes:numAttrs];
        [words[(NSUInteger)i] drawAtPoint:NSMakePoint(110, y - 4) withAttributes:wordAttrs];
    }
    [NSGraphicsContext restoreGraphicsState];

    NSData* png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    NSString* path = @"/tmp/ywd-sheet-smoke.png";
    [png writeToFile:path atomically:YES];
    std::cout << "sheet image: /tmp/ywd-sheet-smoke.png\n";

    VisionOcrService* service = [[VisionOcrService alloc] init];
    NSError* error = nil;
    auto lines = [service recognizeLinesAtPath:path error:&error];
    for (const auto& l : lines) {
        std::cout << "sheet ocr: " << l.text << "\n";
    }
    std::vector<std::string> expected = {"奇观", "据说", "人山人海"};
    auto matches = alignWords(expected, lines);
    check(matches.size() == 3, "photo pipeline match size");
    if (matches.size() == 3) {
        check(matches[0].status == MatchStatus::Correct, "photo pipeline word1");
        check(matches[1].status == MatchStatus::Correct, "photo pipeline word2");
        check(matches[2].status == MatchStatus::Correct, "photo pipeline word3");
    }
}

void testHandwritingPipeline() {
    NSFont* font = [NSFont fontWithName:@"STXingkai" size:42];
    if (!font) {
        std::cout << "handwriting font unavailable; skipped\n";
        return;
    }
    const NSInteger width = 700;
    const NSInteger height = 900;
    NSBitmapImageRep* rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:width
                      pixelsHigh:height
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    if (!rep) {
        check(false, "handwriting bitmap");
        return;
    }
    NSGraphicsContext* ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];
    [[NSColor whiteColor] setFill];
    NSRectFill(NSMakeRect(0, 0, width, height));
    NSDictionary* numAttrs = @{
        NSFontAttributeName: [NSFont monospacedSystemFontOfSize:28 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor colorWithWhite:0.3 alpha:1.0],
    };
    NSDictionary* wordAttrs = @{
        NSFontAttributeName: font,
        NSForegroundColorAttributeName: [NSColor blackColor],
    };
    NSArray<NSString*>* words = @[@"奇观", @"据说", @"霎时"];
    for (NSInteger i = 0; i < (NSInteger)words.count; ++i) {
        const CGFloat y = 700 - i * 100;
        [[NSString stringWithFormat:@"%ld", (long)(i + 1)] drawAtPoint:NSMakePoint(50, y)
                                                        withAttributes:numAttrs];
        [words[(NSUInteger)i] drawAtPoint:NSMakePoint(110, y - 4) withAttributes:wordAttrs];
    }
    [NSGraphicsContext restoreGraphicsState];
    NSData* png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    NSString* path = @"/tmp/ywd-handwriting-smoke.png";
    [png writeToFile:path atomically:YES];

    VisionOcrService* service = [[VisionOcrService alloc] init];
    NSError* error = nil;
    auto lines = [service recognizeLinesAtPath:path error:&error];
    for (const auto& l : lines) {
        std::cout << "handwriting ocr: " << l.text << "\n";
    }
    std::vector<std::string> expected = {"奇观", "据说", "霎时"};
    auto matches = alignWords(expected, lines);
    int correct = 0;
    for (const auto& m : matches) {
        if (m.status == MatchStatus::Correct) ++correct;
    }
    std::cout << "handwriting correct: " << correct << "/3\n";
    check(correct >= 2, "handwriting pipeline recognizes at least 2/3");
}

void testTtsCacheKeys() {
    NSString* xiaoyi = [TtsService edgeCacheKeyForWord:@"奇观" profile:@"xiaoyi"
                                                  rate:145 pitch:48];
    NSString* yunxia = [TtsService edgeCacheKeyForWord:@"奇观" profile:@"yunxia"
                                                  rate:145 pitch:48];
    NSString* xiaoxiao = [TtsService edgeCacheKeyForWord:@"奇观" profile:@"xiaoxiao"
                                                    rate:145 pitch:48];
    NSString* local = [TtsService localCacheKeyForWord:@"奇观" rate:145 pitch:48];
    check([xiaoyi isEqualToString:@"6b2c1822727c4886"],
          "tts xiaoyi cache key matches pregen script");
    check([yunxia isEqualToString:@"087fe8cbcb5f625b"],
          "tts yunxia cache key matches pregen script");
    check([xiaoxiao isEqualToString:@"2afc698cf4e60add"],
          "tts xiaoxiao cache key matches pregen script");
    check([local isEqualToString:@"e77b074ee0fb8068"],
          "tts local fallback key is separate from Edge cache");
    check(![xiaoyi isEqualToString:local], "tts Edge and local keys never collide");
    check([[TtsService edgeCacheKeyForWord:@"奇观" profile:@"unknown"
                                     rate:145 pitch:48] isEqualToString:xiaoyi],
          "tts unknown profile falls back to xiaoyi key");

    NSString* gatewayGirl = [TtsService gatewayCacheKeyForWord:@"奇观" voice:@"girl_real"
                                                          rate:145 pitch:48];
    NSString* gatewayBoy = [TtsService gatewayCacheKeyForWord:@"奇观" voice:@"boy_hero"
                                                         rate:145 pitch:48];
    NSString* gatewayNews = [TtsService gatewayCacheKeyForWord:@"奇观" voice:@"news_f"
                                                          rate:145 pitch:48];
    check([gatewayGirl isEqualToString:@"09a12079b9765f5d"],
          "tts gateway girl_real cache key matches probe script");
    check([gatewayBoy isEqualToString:@"9e7bc3997617e289"],
          "tts gateway boy_hero cache key matches probe script");
    check([gatewayNews isEqualToString:@"4eb80e008861639a"],
          "tts gateway news_f cache key matches probe script");
    check([[TtsService gatewayCacheKeyForWord:@"奇观" voice:@"  "
                                        rate:145 pitch:48] isEqualToString:gatewayGirl],
          "tts empty gateway voice falls back to girl_real key");
    check([[TtsService gatewayCacheKeyForWord:@"奇观" voice:@"girl_9y"
                                        rate:145 pitch:48] isEqualToString:gatewayGirl],
          "tts legacy Kokoro voice migrates to girl_real key");
    check(std::fabs([TtsService gatewayDurationFactorForRate:145] - 1.0) < 0.001,
          "tts gateway duration factor at 145 wpm is neutral");
    check(std::fabs([TtsService gatewayDurationFactorForRate:113] - 1.283) < 0.01,
          "tts gateway duration factor at 113 wpm slows down");
    check(std::fabs([TtsService gatewayDurationFactorForRate:220] - 0.659) < 0.01,
          "tts gateway duration factor at 220 wpm speeds up");
    check(![gatewayGirl isEqualToString:xiaoyi] &&
              ![gatewayGirl isEqualToString:local],
          "tts gateway keys never collide with Edge or local keys");
}

void testTtsCacheSelection() {
    NSString* dir = YWDEnsureSubdirectory(@"selftest-tts-keys");
    NSFileManager* fm = [NSFileManager defaultManager];
    for (NSString* name in [fm contentsOfDirectoryAtPath:dir error:nil]) {
        [fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:nil];
    }

    TtsService* tts = [[TtsService alloc] initWithDirectory:dir];
    tts.speechRate = 145;
    tts.pitchBase = 48;
    tts.cacheEnabled = YES;
    tts.voiceProfile = @"yunxia";

    NSString* yunxiaKey = [TtsService edgeCacheKeyForWord:@"奇观" profile:@"yunxia"
                                                     rate:145 pitch:48];
    NSString* yunxiaPath = [dir stringByAppendingPathComponent:
                                      [yunxiaKey stringByAppendingString:@".wav"]];
    [[NSData data] writeToFile:yunxiaPath atomically:YES];

    NSString* localKey = [TtsService localCacheKeyForWord:@"奇观" rate:145 pitch:48];
    NSString* localPath = [dir stringByAppendingPathComponent:
                                     [localKey stringByAppendingString:@".wav"]];
    [[NSData data] writeToFile:localPath atomically:YES];

    NSError* error = nil;
    NSString* picked = [tts prepareWord:@"奇观" error:&error];
    check([picked isEqualToString:yunxiaPath], "tts prefers prewarmed Edge clip");

    tts.voiceProfile = @"xiaoyi";
    picked = [tts prepareWord:@"奇观" error:&error];
    check([picked isEqualToString:localPath],
          "tts does not reuse another profile's Edge clip");

    tts.voiceProfile = @"yunxia";
    tts.cacheEnabled = NO;
    picked = [tts prepareWord:@"奇观" error:&error];
    check([picked isEqualToString:localPath],
          "tts cache-off ignores prewarmed Edge clip");

    tts.cacheEnabled = YES;
    tts.gatewayBaseURL = @"";
    tts.gatewayVoice = @"girl_real";
    tts.gatewayEnabled = YES;
    NSString* gatewayKey = [TtsService gatewayCacheKeyForWord:@"奇观" voice:@"girl_real"
                                                         rate:145 pitch:48];
    NSString* gatewayPath = [dir stringByAppendingPathComponent:
                                       [gatewayKey stringByAppendingString:@".wav"]];
    [[NSData data] writeToFile:gatewayPath atomically:YES];
    picked = [tts prepareWord:@"奇观" error:&error];
    check([picked isEqualToString:gatewayPath],
          "tts prefers prewarmed gateway clip over Edge");
    tts.gatewayVoice = @"boy_hero";
    picked = [tts prepareWord:@"奇观" error:&error];
    check([picked isEqualToString:yunxiaPath],
          "tts gateway voice isolation falls back to Edge");
    tts.gatewayEnabled = NO;
    picked = [tts prepareWord:@"奇观" error:&error];
    check([picked isEqualToString:yunxiaPath],
          "tts gateway-off ignores prewarmed gateway clip");
}

void testGatewayLive() {
    const char* env = std::getenv("YWD_TTS_GATEWAY_URL");
    if (!env || !*env) {
        std::cout << "skip: tts gateway live (set YWD_TTS_GATEWAY_URL to run)\n";
        return;
    }
    NSString* dir = YWDEnsureSubdirectory(@"selftest-tts-gateway");
    TtsService* tts = [[TtsService alloc] initWithDirectory:dir];
    tts.gatewayEnabled = YES;
    tts.gatewayBaseURL = [NSString stringWithUTF8String:env];
    tts.gatewayVoice = @"girl_real";

    NSString* summary = nil;
    NSError* error = nil;
    BOOL ok = [tts probeGatewayWithSummary:&summary error:&error];
    check(ok, "tts gateway health probe");
    if (ok) {
        std::cout << "gateway: " << (summary.UTF8String ?: "") << "\n";
    } else {
        std::cerr << "gateway probe error: "
                  << (error.localizedDescription.UTF8String ?: "") << "\n";
    }

    if (ok) {
        error = nil;
        NSString* path = [tts prepareWord:@"奇观" error:&error];
        check(path.length > 0, "tts gateway synthesis returns audio");
        if (path.length > 0) {
            NSDictionary* attrs =
                [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
            check([attrs[NSFileSize] longLongValue] > 1000,
                  "tts gateway audio non-trivial");
            std::cout << "gateway tts: " << path.UTF8String << "\n";
        } else {
            std::cerr << "gateway tts error: "
                      << (error.localizedDescription.UTF8String ?: "") << "\n";
        }
    }
}

void testPhotoOrientation() {
    const NSInteger width = 900;
    const NSInteger height = 600;
    NSBitmapImageRep* rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:width
                      pixelsHigh:height
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    if (!rep) {
        check(false, "photo orientation bitmap");
        return;
    }
    NSGraphicsContext* ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];
    [[NSColor whiteColor] setFill];
    NSRectFill(NSMakeRect(0, 0, width, height));
    NSDictionary* attrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:56 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor blackColor],
    };
    NSDictionary* smallAttrs = @{
        NSFontAttributeName: [NSFont systemFontOfSize:32 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: [NSColor blackColor],
    };
    [@"听写纸 姓名 日期 班级" drawAtPoint:NSMakePoint(60, 500) withAttributes:smallAttrs];
    [@"奇观 据说 人山人海" drawAtPoint:NSMakePoint(60, 280) withAttributes:attrs];
    [@"上册·方块探险者" drawAtPoint:NSMakePoint(60, 50) withAttributes:smallAttrs];
    [NSGraphicsContext restoreGraphicsState];

    NSString* dir = YWDEnsureSubdirectory(@"selftest-photo");
    NSFileManager* fm = [NSFileManager defaultManager];
    for (NSString* name in [fm contentsOfDirectoryAtPath:dir error:nil]) {
        [fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:nil];
    }

    // Simulate a sideways camera frame: rotate the upright sheet one quarter
    // turn, then let PhotoService find and undo it.
    CGImageRef sideways = [PhotoService newRotatedImage:rep.CGImage clockwiseTurns:1];
    check(sideways != NULL, "photo rotation helper creates image");
    if (!sideways) return;
    NSBitmapImageRep* sidewaysRep = [[NSBitmapImageRep alloc] initWithCGImage:sideways];
    CGImageRelease(sideways);
    NSData* sidewaysJPEG = [sidewaysRep
        representationUsingType:NSBitmapImageFileTypeJPEG
                     properties:@{NSImageCompressionFactor: @0.92}];
    NSString* sidewaysPath = [dir stringByAppendingPathComponent:@"sideways.jpg"];
    [sidewaysJPEG writeToFile:sidewaysPath atomically:YES];

    NSInteger turns = 0;
    NSError* error = nil;
    BOOL normalized = [PhotoService normalizeOrientationAtPath:sidewaysPath
                                                 appliedTurns:&turns
                                                        error:&error];
    check(normalized, "photo orientation normalization succeeds");
    // The synthetic frame was rotated one quarter turn; restoring it needs
    // three turns in the same convention (1 + 3 = 4 = upright).
    check(turns == 3, "photo orientation detects the inverse quarter turn");

    VisionOcrService* ocr = [[VisionOcrService alloc] init];
    auto lines = [ocr recognizeLinesAtPath:sidewaysPath error:&error];
    bool found = false;
    for (const auto& line : lines) {
        std::cout << "photo ocr: " << line.text << "\n";
        if (line.text.find("奇观") != std::string::npos ||
            line.text.find("据说") != std::string::npos ||
            line.text.find("人山人海") != std::string::npos) {
            found = true;
        }
    }
    check(found, "photo orientation restores readable text");

    NSBitmapImageRep* uprightRep = [[NSBitmapImageRep alloc] initWithCGImage:rep.CGImage];
    NSData* uprightJPEG = [uprightRep
        representationUsingType:NSBitmapImageFileTypeJPEG
                     properties:@{NSImageCompressionFactor: @0.92}];
    NSString* uprightPath = [dir stringByAppendingPathComponent:@"upright.jpg"];
    [uprightJPEG writeToFile:uprightPath atomically:YES];
    NSInteger uprightTurns = 99;
    normalized = [PhotoService normalizeOrientationAtPath:uprightPath
                                            appliedTurns:&uprightTurns
                                                   error:&error];
    check(normalized && uprightTurns == 0,
          "photo orientation leaves upright images untouched");
}

void testPhotoOrientationLive() {
    const char* env = std::getenv("YWD_PHOTO_TEST_PATH");
    if (!env || !*env) {
        std::cout << "skip: photo orientation live (set YWD_PHOTO_TEST_PATH to run)\n";
        return;
    }
    NSString* source = [NSString stringWithUTF8String:env];
    NSString* copy = [NSTemporaryDirectory()
        stringByAppendingPathComponent:@"ywd-photo-orientation-live.jpg"];
    NSFileManager* fm = [NSFileManager defaultManager];
    [fm removeItemAtPath:copy error:nil];
    if (![fm copyItemAtPath:source toPath:copy error:nil]) {
        check(false, "photo orientation live copies sample");
        return;
    }

    NSInteger turns = 0;
    NSError* error = nil;
    BOOL normalized = [PhotoService normalizeOrientationAtPath:copy
                                                 appliedTurns:&turns
                                                        error:&error];
    check(normalized, "photo orientation live normalization");
    std::cout << "photo orientation live turns=" << turns << "\n";

    VisionOcrService* ocr = [[VisionOcrService alloc] init];
    auto lines = [ocr recognizeLinesAtPath:copy error:&error];
    check(!lines.empty(), "photo orientation live OCR returns lines");
    for (std::size_t i = 0; i < lines.size() && i < 8; ++i) {
        std::cout << "photo live ocr: " << lines[i].text << "\n";
    }
}

void testSettings() {
    NSString* dir = YWDEnsureSubdirectory(@"selftest-settings");
    NSString* path = [dir stringByAppendingPathComponent:@"settings.json"];
    [[NSFileManager defaultManager] removeItemAtPath:path error:nil];

    SettingsStore* store = [[SettingsStore alloc] initWithDirectory:dir];
    AppSettings* defaults = [store loadSettings];
    check(defaults.speechRate == 145, "settings default speech rate");
    check(defaults.pitchBase == 48, "settings default pitch");
    check(defaults.repeats == 2, "settings default repeats");
    check(defaults.voiceEnabled && defaults.sfxEnabled && !defaults.musicEnabled,
          "settings default sound switches");
    check(defaults.edgeTtsCacheEnabled, "settings default edge cache on");
    check([defaults.voiceProfile isEqualToString:@"xiaoyi"], "settings default voice profile");
    check(defaults.ttsProxy.length == 0, "settings default proxy empty");
    check(!defaults.lanTtsEnabled, "settings default LAN TTS off");
    check([defaults.lanTtsBaseURL isEqualToString:YWDGatewayDefaultBaseURL()],
          "settings default LAN TTS address");
    check([defaults.lanTtsVoice isEqualToString:@"girl_real"],
          "settings default LAN TTS voice");
    check([defaults.theme isEqualToString:@"light-blue"], "settings default theme");

    defaults.speechRate = 999;
    defaults.pitchBase = 5;
    defaults.repeats = 9;
    defaults.waitSeconds = 99;
    defaults.voiceVolume = -1.0;
    defaults.sfxVolume = 2.0;
    defaults.focusMode = YES;
    defaults.voiceProfile = @"unknown-profile";
    defaults.ttsProxy = @"  127.0.0.1:9098  ";
    defaults.lanTtsEnabled = YES;
    defaults.lanTtsBaseURL = @"  192.168.50.249:8080/  ";
    defaults.lanTtsVoice = @"boy_hero";
    NSError* error = nil;
    check([store saveSettings:defaults error:&error], "settings save succeeds");
    AppSettings* loaded = [store loadSettings];
    check(loaded.speechRate == 220, "settings clamps speech rate");
    check(loaded.pitchBase == 30, "settings clamps pitch");
    check(loaded.repeats == 3, "settings clamps repeats");
    check(loaded.waitSeconds == 15.0, "settings clamps wait");
    check(loaded.voiceVolume == 0.0, "settings clamps voice volume");
    check(loaded.sfxVolume == 1.0, "settings clamps sfx volume");
    check(loaded.focusMode, "settings persists focus mode");
    check([loaded.voiceProfile isEqualToString:@"xiaoyi"],
          "settings normalizes unknown voice profile");
    check([loaded.ttsProxy isEqualToString:@"127.0.0.1:9098"],
          "settings trims proxy");
    check(loaded.lanTtsEnabled, "settings persists LAN TTS enabled");
    check([loaded.lanTtsBaseURL isEqualToString:@"192.168.50.249:8080"],
          "settings trims LAN TTS address trailing slash");
    check([loaded.lanTtsVoice isEqualToString:@"boy_hero"],
          "settings persists LAN TTS voice");

    defaults.lanTtsVoice = @"   ";
    defaults.lanTtsBaseURL = @"";
    check([store saveSettings:defaults error:&error], "settings saves blank LAN TTS fields");
    AppSettings* blankGateway = [store loadSettings];
    check([blankGateway.lanTtsVoice isEqualToString:@"girl_real"],
          "settings normalizes blank LAN TTS voice");
    check(blankGateway.lanTtsBaseURL.length == 0,
          "settings keeps deliberately blank LAN TTS address");
    defaults.lanTtsBaseURL = YWDGatewayDefaultBaseURL();
    defaults.lanTtsVoice = @"boy_hero";

    defaults.voiceProfile = @"yunxia";
    defaults.ttsProxy = @"";
    check([store saveSettings:defaults error:&error], "settings saves yunxia profile");
    AppSettings* yunxia = [store loadSettings];
    check([yunxia.voiceProfile isEqualToString:@"yunxia"],
          "settings persists yunxia profile");

    [@"{not json" writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    AppSettings* fallback = [store loadSettings];
    check(fallback.speechRate == 145, "corrupt settings fall back to defaults");
}

void testPinyin() {
    NSString* pinyin = YWDPinyinForWord(@"奇观");
    std::cout << "pinyin 奇观 -> " << pinyin.UTF8String << "\n";
    check(pinyin.length > 0, "pinyin non-empty");
    check([pinyin rangeOfString:@"q"].location != NSNotFound, "pinyin starts with q sound");
    check([pinyin rangeOfString:@"奇"].location == NSNotFound, "pinyin contains no hanzi");
    check([pinyin containsString:@" "], "pinyin separates syllables");
    check([pinyin rangeOfString:@"í"].location != NSNotFound ||
          [pinyin rangeOfString:@"ī"].location != NSNotFound ||
          [pinyin rangeOfString:@"i"].location != NSNotFound,
          "pinyin preserves a tone-vowel");

    NSString* sha = YWDPinyinForWord(@"霎时");
    std::cout << "pinyin 霎时 -> " << sha.UTF8String << "\n";
    check([sha hasPrefix:@"sh"], "pinyin handles sh initial");
    check(YWDPinyinForWord(@"").length == 0, "empty word gives empty pinyin");
}

void testBundledAssets() {
    NSString* logo = [YWDImagesDirectory() stringByAppendingPathComponent:@"logo.png"];
    NSImage* image = [[NSImage alloc] initWithContentsOfFile:logo];
    check(image != nil, "logo.png loads from images directory");
    if (image) {
        std::cout << "logo size: " << image.size.width << "x" << image.size.height << "\n";
        check(image.size.width > 0 && image.size.height > 0, "logo has a drawable size");
    }
}

void testPdf() {
    NSError* error = nil;
    NSString* dir = YWDEnsureSubdirectory(@"print");
    PdfSheetService* service = [[PdfSheetService alloc] init];
    NSString* path = [service generateSheetForTitle:@"第1课 · 听写纸"
                                          subtitle:@"第一单元 · 方块探险者"
                                         wordCount:11
                                       toDirectory:dir
                                             error:&error];
    check(path.length > 0, "pdf generated");
    if (path.length > 0) {
        NSDictionary* attrs = [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil];
        check([attrs[NSFileSize] longLongValue] > 1000, "pdf non-trivial size");
        std::cout << "pdf: " << path.UTF8String << "\n";
    } else {
        std::cerr << "pdf error: " << (error.localizedDescription.UTF8String ?: "") << "\n";
    }
}

void testOcr() {
    const NSInteger width = 900;
    const NSInteger height = 520;
    NSBitmapImageRep* rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:width
                      pixelsHigh:height
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    if (!rep) {
        check(false, "ocr test bitmap");
        return;
    }
    NSGraphicsContext* ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:ctx];
    [[NSColor whiteColor] setFill];
    NSRectFill(NSMakeRect(0, 0, width, height));
    NSDictionary* attrs = @{
        NSFontAttributeName: [NSFont boldSystemFontOfSize:64],
        NSForegroundColorAttributeName: [NSColor blackColor],
    };
    [@"奇观" drawAtPoint:NSMakePoint(60, 380) withAttributes:attrs];
    [@"霎时" drawAtPoint:NSMakePoint(60, 250) withAttributes:attrs];
    [@"模糊" drawAtPoint:NSMakePoint(60, 120) withAttributes:attrs];
    [NSGraphicsContext restoreGraphicsState];

    NSData* png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    NSString* path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"ywd-ocr-smoke.png"];
    [png writeToFile:path atomically:YES];

    VisionOcrService* service = [[VisionOcrService alloc] init];
    NSError* error = nil;
    auto lines = [service recognizeLinesAtPath:path error:&error];
    check(!lines.empty(), "ocr returns lines");
    bool found = false;
    for (const auto& l : lines) {
        std::cout << "ocr: " << l.text << " (" << l.confidence << ")\n";
        if (l.text.find("奇观") != std::string::npos ||
            l.text.find("霎时") != std::string::npos ||
            l.text.find("模糊") != std::string::npos) {
            found = true;
        }
    }
    check(found, "ocr recognizes one of the sample words");
    if (!found && error) {
        std::cerr << "ocr error: " << (error.localizedDescription.UTF8String ?: "") << "\n";
    }
}

}  // namespace

int YWD_RunSelfTest(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        failures = 0;
        std::cout << "== YuwenDictation self-test ==\n";
        std::cout << "data dir: " << YWDDataDirectory().UTF8String << "\n";
        testData();
        testMatching();
        testScoring();
        testLeitner();
        testProgressStore();
        testTts();
        testTtsCacheKeys();
        testTtsCacheSelection();
        testGatewayLive();
        testPhotoOrientation();
        testPhotoOrientationLive();
        testCameras();
        testSettings();
        testPinyin();
        testBundledAssets();
        testPdf();
        testOcr();
        testPhotoSheetPipeline();
        testHandwritingPipeline();
        if (failures == 0) {
            std::cout << "SELF-TEST PASSED\n";
            return 0;
        }
        std::cerr << failures << " self-test failure(s)\n";
        return 1;
    }
}
