#import "MainViewController.h"

#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#include <algorithm>
#include <cmath>
#include <string>
#include <vector>

#include "DateUtil.h"
#include "Leitner.h"
#include "MatchEngine.h"
#include "Models.h"
#include "ScoreRules.h"
#import "AppPaths.h"
#import "AudioService.h"
#import "CameraService.h"
#import "MascotButton.h"
#import "PdfSheetService.h"
#import "PinyinService.h"
#import "ProgressStore.h"
#import "TtsService.h"
#import "VisionOcrService.h"
#import "WordBookLoader.h"

static const CGFloat kWindowW = 1100;
static const CGFloat kWindowH = 760;
static const CGFloat kHeaderH = 64;
static const CGFloat kPageH = 696;

static NSColor* YWDBG() {
    return [NSColor colorWithSRGBRed:0.918 green:0.957 blue:0.992 alpha:1.0];
}
static NSColor* YWDCard() {
    return [NSColor colorWithSRGBRed:1.0 green:1.0 blue:1.0 alpha:1.0];
}
static NSColor* YWDHeader() {
    return [NSColor colorWithSRGBRed:0.843 green:0.918 blue:0.996 alpha:1.0];
}
static NSColor* YWDHeaderDeep() {
    return [NSColor colorWithSRGBRed:0.741 green:0.866 blue:0.980 alpha:1.0];
}
static NSColor* YWDText() {
    return [NSColor colorWithSRGBRed:0.075 green:0.180 blue:0.290 alpha:1.0];
}
static NSColor* YWDDim() {
    return [NSColor colorWithSRGBRed:0.333 green:0.463 blue:0.588 alpha:1.0];
}
static NSColor* YWDAccent() {
    return [NSColor colorWithSRGBRed:0.078 green:0.467 blue:0.824 alpha:1.0];
}
static NSColor* YWDAccentSoft() {
    return [NSColor colorWithSRGBRed:0.843 green:0.918 blue:0.996 alpha:1.0];
}
static NSColor* YWDYellow() {
    return [NSColor colorWithSRGBRed:0.780 green:0.482 blue:0.020 alpha:1.0];
}
static NSColor* YWDRed() {
    return [NSColor colorWithSRGBRed:0.776 green:0.235 blue:0.208 alpha:1.0];
}
static NSColor* YWDBorder() {
    return [NSColor colorWithSRGBRed:0.702 green:0.831 blue:0.949 alpha:1.0];
}
static NSColor* YWDCodeBG() {
    return [NSColor colorWithSRGBRed:0.957 green:0.980 blue:1.0 alpha:1.0];
}
static NSColor* YWDCodeText() {
    return [NSColor colorWithSRGBRed:0.102 green:0.251 blue:0.400 alpha:1.0];
}

@interface YWDGradientView : NSView
@end

@implementation YWDGradientView

- (BOOL)wantsUpdateLayer {
    return YES;
}

- (CALayer*)makeBackingLayer {
    return [CAGradientLayer layer];
}

- (void)updateLayer {
    [super updateLayer];
    CAGradientLayer* gradient = (CAGradientLayer*)self.layer;
    gradient.colors = @[
        (__bridge id)[NSColor colorWithSRGBRed:0.976 green:0.992 blue:1.0 alpha:1.0].CGColor,
        (__bridge id)[NSColor colorWithSRGBRed:0.890 green:0.941 blue:0.992 alpha:1.0].CGColor,
        (__bridge id)[NSColor colorWithSRGBRed:0.824 green:0.902 blue:0.980 alpha:1.0].CGColor,
    ];
    gradient.locations = @[@0.0, @0.55, @1.0];
    gradient.startPoint = CGPointMake(0.0, 1.0);
    gradient.endPoint = CGPointMake(1.0, 0.0);
}

@end

static NSString* S(const std::string& s) {
    return [NSString stringWithUTF8String:s.c_str()] ?: @"";
}

static std::string SS(NSString* s) {
    return s.UTF8String ? std::string(s.UTF8String) : std::string();
}

static NSString* starsText(int stars) {
    stars = std::clamp(stars, 0, 3);
    NSMutableString* out = [NSMutableString string];
    for (int i = 0; i < 3; ++i) {
        [out appendString:(i < stars ? @"★" : @"☆")];
    }
    return out;
}

static std::string escapeCpp(const std::string& s) {
    std::string out;
    out.reserve(s.size() + 4);
    for (char c : s) {
        if (c == '\\' || c == '"') out.push_back('\\');
        out.push_back(c);
    }
    return out;
}

@interface PhotoRow : NSObject
@property (nonatomic, copy) NSString* expected;
@property (nonatomic, copy) NSString* recognized;
@property (nonatomic) NSInteger status;
@property (nonatomic, strong) NSSegmentedControl* control;
@end

@implementation PhotoRow
@end

struct LessonRef {
    int unitIndex = 0;
    int sectionIndex = 0;
};

@interface MainViewController () {
    WordBook _book;
    GameProfile _profile;
    std::vector<LessonRef> _lessonRefs;
    std::string _currentLevelId;
    std::string _currentLevelLabel;
    std::string _currentUnitName;
    std::vector<std::string> _currentWords;
    std::vector<WordMeta> _currentMetas;
    BOOL _isReview;
    NSInteger _dictationIndex;
    NSTimer* _secondPlayTimer;
    NSTimer* _advanceTimer;
    NSView* _dictationPage;
    NSView* _photoPage;
    NSString* _currentImagePath;
    NSMutableArray<PhotoRow*>* _photoRows;
    NSArray<CameraDevice*>* _cameraDevices;
    Reward _lastReward;
    RoundSummary _lastSummary;
    std::string _lastLevelId;
    NSString* _lastPraise;
    NSString* _lastSuggestion;
    NSTimer* _mascotHideTimer;
}

@property (nonatomic, strong) ProgressStore* store;
@property (nonatomic, strong) TtsService* tts;
@property (nonatomic, strong) CameraService* cameras;
@property (nonatomic, strong) VisionOcrService* ocr;
@property (nonatomic, strong) PdfSheetService* pdf;
@property (nonatomic, strong) AudioService* audio;

@property (nonatomic, strong) NSView* pageContainer;
@property (nonatomic, strong) NSView* currentPage;
@property (nonatomic, strong) NSTextField* statsLabel;
@property (nonatomic, strong) MascotButton* mascot;
@property (nonatomic, strong) NSView* mascotBubble;
@property (nonatomic, strong) NSTextField* mascotBubbleLabel;

@property (nonatomic, strong) NSTextField* dictationProgressLabel;
@property (nonatomic, strong) NSTextField* dictationPinyinLabel;
@property (nonatomic, strong) NSTextField* dictationStatusLabel;
@property (nonatomic, strong) NSProgressIndicator* dictationProgress;
@property (nonatomic, strong) NSButton* pauseButton;

@property (nonatomic, strong) NSPopUpButton* cameraPopup;
@property (nonatomic, strong) NSImageView* photoImageView;
@property (nonatomic, strong) NSTextField* photoStatusLabel;
@property (nonatomic, strong) NSButton* analyzeButton;
@property (nonatomic, strong) NSButton* confirmButton;
@property (nonatomic, strong) NSView* resultDoc;
@property (nonatomic, strong) NSScrollView* resultScroll;

@property (nonatomic) BOOL paused;

@end

@implementation MainViewController

- (void)loadView {
    self.view = [[YWDGradientView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kWindowH)];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.wantsLayer = YES;
    _photoRows = [NSMutableArray array];
    _dictationIndex = 0;
    _isReview = NO;
    self.paused = NO;

    self.store = [[ProgressStore alloc] initWithDirectory:YWDAppSupportDirectory()];
    _profile = [self.store loadProfile];

    self.tts = [[TtsService alloc] initWithDirectory:YWDEnsureSubdirectory(@"tts")];
    self.cameras = [[CameraService alloc] init];
    self.ocr = [[VisionOcrService alloc] init];
    self.pdf = [[PdfSheetService alloc] init];
    self.audio = [[AudioService alloc] initWithDirectory:YWDAssetsDirectory()];

    NSError* error = nil;
    if (![WordBookLoader loadBook:_book dataDir:YWDDataDirectory() error:&error]) {
        [self showDataError:error];
        return;
    }
    for (std::size_t u = 0; u < _book.units.size(); ++u) {
        for (std::size_t s = 0; s < _book.units[u].sections.size(); ++s) {
            _lessonRefs.push_back({static_cast<int>(u), static_cast<int>(s)});
        }
    }
    [self buildShell];
    [self showMap];
}

#pragma mark - Shell

- (NSTextField*)labelWithText:(NSString*)text
                        frame:(NSRect)frame
                         font:(NSFont*)font
                        color:(NSColor*)color {
    NSTextField* label = [[NSTextField alloc] initWithFrame:frame];
    label.stringValue = text ?: @"";
    label.bezeled = NO;
    label.editable = NO;
    label.selectable = NO;
    label.drawsBackground = NO;
    label.font = font;
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

- (NSButton*)buttonWithTitle:(NSString*)title
                       frame:(NSRect)frame
                      action:(SEL)action {
    NSButton* button = [NSButton buttonWithTitle:title target:self action:action];
    button.frame = frame;
    button.bezelStyle = NSBezelStyleRounded;
    button.font = [NSFont systemFontOfSize:15 weight:NSFontWeightSemibold];
    return button;
}

- (NSView*)cardWithFrame:(NSRect)frame {
    NSView* card = [[NSView alloc] initWithFrame:frame];
    card.wantsLayer = YES;
    card.layer.backgroundColor = YWDCard().CGColor;
    card.layer.cornerRadius = 14;
    card.layer.borderWidth = 1;
    card.layer.borderColor = YWDBorder().CGColor;
    card.layer.shadowColor = [NSColor colorWithSRGBRed:0.15 green:0.40 blue:0.66 alpha:0.18].CGColor;
    card.layer.shadowRadius = 10;
    card.layer.shadowOffset = CGSizeMake(0, -2);
    card.layer.shadowOpacity = 1;
    return card;
}

- (void)buildShell {
    NSView* header = [[NSView alloc] initWithFrame:NSMakeRect(0, kWindowH - kHeaderH,
                                                              kWindowW, kHeaderH)];
    header.wantsLayer = YES;
    header.layer.backgroundColor = YWDHeader().CGColor;
    header.layer.borderWidth = 1;
    header.layer.borderColor = YWDHeaderDeep().CGColor;
    header.autoresizingMask = NSViewWidthSizable | NSViewMinYMargin;
    [self.view addSubview:header];

    NSString* logoPath = [YWDImagesDirectory() stringByAppendingPathComponent:@"logo.png"];
    self.mascot = [[MascotButton alloc] initWithImagePath:logoPath];
    self.mascot.frame = NSMakeRect(12, 8, 48, 48);
    self.mascot.target = self;
    self.mascot.action = @selector(mascotTapped:);
    self.mascot.toolTip = @"点我和小葵打个招呼";
    [header addSubview:self.mascot];

    NSTextField* title = [self labelWithText:@"汉字探险 · 四年级上册"
                                       frame:NSMakeRect(70, 20, 330, 26)
                                        font:[NSFont systemFontOfSize:20 weight:NSFontWeightBold]
                                       color:YWDText()];
    [header addSubview:title];

    self.statsLabel = [self labelWithText:@""
                                   frame:NSMakeRect(420, 22, 290, 22)
                                    font:[NSFont monospacedSystemFontOfSize:14 weight:NSFontWeightMedium]
                                   color:YWDYellow()];
    self.statsLabel.alignment = NSTextAlignmentRight;
    [header addSubview:self.statsLabel];

    NSButton* map = [self buttonWithTitle:@"地图"
                                    frame:NSMakeRect(720, 16, 70, 32)
                                   action:@selector(showMapAction)];
    [header addSubview:map];
    NSButton* errors = [self buttonWithTitle:@"错词本"
                                       frame:NSMakeRect(798, 16, 80, 32)
                                      action:@selector(showErrorsAction)];
    [header addSubview:errors];
    NSButton* sound = [NSButton checkboxWithTitle:@"声音"
                                           target:self
                                           action:@selector(toggleSound:)];
    sound.frame = NSMakeRect(886, 22, 75, 22);
    sound.state = NSControlStateValueOn;
    [header addSubview:sound];
    NSButton* music = [NSButton checkboxWithTitle:@"音乐" target:self action:@selector(toggleMusic:)];
    music.frame = NSMakeRect(969, 22, 70, 22);
    music.state = NSControlStateValueOff;
    [header addSubview:music];

    self.pageContainer = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kPageH)];
    self.pageContainer.wantsLayer = YES;
    self.pageContainer.layer.backgroundColor = [NSColor clearColor].CGColor;
    self.pageContainer.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.view addSubview:self.pageContainer];

    self.mascotBubble = [[NSView alloc] initWithFrame:NSMakeRect(292, 18, 516, 42)];
    self.mascotBubble.wantsLayer = YES;
    self.mascotBubble.layer.backgroundColor =
        [NSColor colorWithSRGBRed:1.0 green:1.0 blue:1.0 alpha:0.96].CGColor;
    self.mascotBubble.layer.cornerRadius = 15;
    self.mascotBubble.layer.borderWidth = 1;
    self.mascotBubble.layer.borderColor = YWDBorder().CGColor;
    self.mascotBubble.layer.shadowColor = [NSColor colorWithWhite:0.1 alpha:0.18].CGColor;
    self.mascotBubble.layer.shadowRadius = 8;
    self.mascotBubble.layer.shadowOffset = CGSizeMake(0, -2);
    self.mascotBubble.layer.shadowOpacity = 1;
    self.mascotBubble.hidden = YES;
    [self.view addSubview:self.mascotBubble];

    self.mascotBubbleLabel = [self labelWithText:@""
                                           frame:NSMakeRect(16, 10, 484, 22)
                                            font:[NSFont systemFontOfSize:14 weight:NSFontWeightSemibold]
                                           color:YWDText()];
    self.mascotBubbleLabel.alignment = NSTextAlignmentCenter;
    [self.mascotBubble addSubview:self.mascotBubbleLabel];

    [self updateStats];
}

- (void)setPage:(NSView*)page {
    if (self.currentPage) {
        [self.currentPage removeFromSuperview];
    }
    page.frame = self.pageContainer.bounds;
    page.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [self.pageContainer addSubview:page];
    self.currentPage = page;
}

- (void)updateStats {
    self.statsLabel.stringValue = [NSString stringWithFormat:@"★ %d   XP %d   能量币 %d",
                                                             _profile.totalStars(),
                                                             _profile.xp,
                                                             _profile.coins];
}

#pragma mark - Mascot

- (void)mascotTapped:(id)sender {
    NSArray<NSString*>* lines = @[
        @"小葵在基地等你，写对一个词就充一格能量！",
        @"听不清就按“重播”，把拼音看清楚再写。",
        @"写完先自己检查一遍，再拍照，会更稳。",
        @"慢慢写，写对比写快更重要。",
        @"今天的努力，会变成明天的星星。",
    ];
    [self showMascotMessage:lines[arc4random_uniform((uint32_t)lines.count)]];
}

- (void)showMascotMessage:(NSString*)message {
    if (message.length == 0) return;
    [self.mascot pulse];
    self.mascotBubbleLabel.stringValue = message;

    const BOOL wasHidden = self.mascotBubble.hidden;
    self.mascotBubble.hidden = NO;
    if (wasHidden) {
        self.mascotBubble.alphaValue = 0.0;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext* context) {
            context.duration = 0.18;
            self.mascotBubble.animator.alphaValue = 1.0;
        }];
    }

    [_mascotHideTimer invalidate];
    __weak MainViewController* weakSelf = self;
    _mascotHideTimer = [NSTimer scheduledTimerWithTimeInterval:4.0
                                                       repeats:NO
                                                         block:^(NSTimer* timer) {
        MainViewController* s = weakSelf;
        if (!s || s.mascotBubble.hidden) return;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext* context) {
            context.duration = 0.22;
            s.mascotBubble.animator.alphaValue = 0.0;
        } completionHandler:^{
            s.mascotBubble.hidden = YES;
            s.mascotBubble.alphaValue = 1.0;
        }];
    }];
}

- (void)showDataError:(NSError*)error {
    NSView* page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kPageH)];
    NSTextField* title = [self labelWithText:@"数据加载失败"
                                       frame:NSMakeRect(40, 560, 900, 32)
                                        font:[NSFont systemFontOfSize:24 weight:NSFontWeightBold]
                                       color:YWDRed()];
    [page addSubview:title];
    NSTextField* msg = [self labelWithText:error.localizedDescription ?: @"未知错误"
                                     frame:NSMakeRect(40, 420, 1000, 120)
                                      font:[NSFont systemFontOfSize:15]
                                     color:YWDText()];
    msg.lineBreakMode = NSLineBreakByWordWrapping;
    msg.maximumNumberOfLines = 5;
    [page addSubview:msg];
    [self.view addSubview:page];
    self.currentPage = page;
}

- (void)showMapAction {
    [self showMap];
}

- (void)showErrorsAction {
    [self showErrors];
}

- (void)toggleSound:(NSButton*)sender {
    const BOOL on = (sender.state == NSControlStateValueOn);
    self.tts.muted = !on;
    self.audio.sfxEnabled = on;
}

- (void)toggleMusic:(NSButton*)sender {
    const BOOL on = (sender.state == NSControlStateValueOn);
    self.audio.musicEnabled = on;
    if (on) {
        if (_dictationPage != self.currentPage && _photoPage != self.currentPage) {
            [self.audio playBGM];
        }
    } else {
        [self.audio stopBGM];
    }
}

- (void)stopDictation {
    [self cancelDictationTimers];
    [self.tts stop];
    self.paused = NO;
    _dictationPage = nil;
}

- (void)cancelDictationTimers {
    if (_secondPlayTimer) {
        [_secondPlayTimer invalidate];
        _secondPlayTimer = nil;
    }
    if (_advanceTimer) {
        [_advanceTimer invalidate];
        _advanceTimer = nil;
    }
}

#pragma mark - Map

- (void)showMap {
    [self stopDictation];
    _currentImagePath = nil;
    [_photoRows removeAllObjects];

    NSView* page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kPageH)];

    NSScrollView* scroll = [[NSScrollView alloc] initWithFrame:page.bounds];
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    scroll.hasVerticalScroller = YES;
    scroll.drawsBackground = NO;
    scroll.autohidesScrollers = YES;
    [page addSubview:scroll];

    const CGFloat docWidth = kWindowW - 80;
    const CGFloat cardH = 150;
    const CGFloat cardGap = 12;
    const CGFloat docH = 5 * (cardH + cardGap) + 50;
    NSView* doc = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, docWidth, docH)];
    scroll.documentView = doc;

    NSTextField* hint = [self labelWithText:@"选择关卡 · 每写对一个词，就给方块基地充能"
                                      frame:NSMakeRect(0, docH - 34, docWidth, 24)
                                       font:[NSFont systemFontOfSize:14 weight:NSFontWeightMedium]
                                      color:YWDDim()];
    [doc addSubview:hint];

    NSInteger flat = 0;
    for (std::size_t u = 0; u < _book.units.size(); ++u) {
        const Unit& unit = _book.units[u];
        const CGFloat cardY = docH - 50 - (u + 1) * (cardH + cardGap);
        NSView* card = [self cardWithFrame:NSMakeRect(0, cardY, docWidth, cardH)];
        [doc addSubview:card];

        NSTextField* region = [self labelWithText:S(unit.name)
                                           frame:NSMakeRect(20, cardH - 40, 500, 24)
                                            font:[NSFont systemFontOfSize:18 weight:NSFontWeightBold]
                                           color:YWDAccent()];
        [card addSubview:region];

        for (std::size_t s = 0; s < unit.sections.size(); ++s) {
            const Section& section = unit.sections[s];
            const std::string levelId = std::to_string(unit.unit) + "-" + std::to_string(s);
            int stars = 0;
            auto it = _profile.stars.find(levelId);
            if (it != _profile.stars.end()) stars = it->second;

            NSInteger col = static_cast<NSInteger>(s % 3);
            NSInteger row = static_cast<NSInteger>(s / 3);
            NSRect frame = NSMakeRect(20 + col * 320, 70 - row * 62, 300, 46);

            NSString* title = [NSString stringWithFormat:@"%@  ·  %lu词  %@",
                                                        S(section.label),
                                                        (unsigned long)section.words.size(),
                                                        starsText(stars)];
            NSButton* button = [self buttonWithTitle:title frame:frame action:@selector(lessonTapped:)];
            button.tag = flat;
            button.bezelColor = (stars > 0 ? YWDAccent() : YWDAccentSoft());
            [card addSubview:button];
            ++flat;
        }
    }
    [scroll.contentView scrollToPoint:NSMakePoint(0, MAX(0, docH - scroll.contentView.bounds.size.height))];
    [scroll reflectScrolledClipView:scroll.contentView];

    [self setPage:page];
    [self.audio playBGM];
    [self showMascotMessage:(_profile.totalStars() == 0
        ? @"先选第 1 课，方块基地等你充能！"
        : @"今天想挑战哪一关？写完记得拍照评分。")];
}

- (void)lessonTapped:(NSButton*)sender {
    NSInteger idx = sender.tag;
    if (idx < 0 || idx >= static_cast<NSInteger>(_lessonRefs.size())) return;
    const LessonRef ref = _lessonRefs[static_cast<std::size_t>(idx)];
    const Unit& unit = _book.units[static_cast<std::size_t>(ref.unitIndex)];
    const Section& section = unit.sections[static_cast<std::size_t>(ref.sectionIndex)];
    _currentUnitName = unit.name;
    _currentLevelLabel = section.label;
    _currentLevelId = std::to_string(unit.unit) + "-" + std::to_string(ref.sectionIndex);
    _currentWords = section.words;
    _currentMetas = section.metas;
    _isReview = NO;
    [self showBriefing];
}

#pragma mark - Briefing

- (void)showBriefing {
    [self stopDictation];
    NSView* page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kPageH)];

    NSTextField* title = [self labelWithText:[NSString stringWithFormat:@"任务简报 · %@", S(_currentLevelLabel)]
                                       frame:NSMakeRect(24, 640, 800, 30)
                                        font:[NSFont systemFontOfSize:24 weight:NSFontWeightBold]
                                       color:YWDText()];
    [page addSubview:title];

    NSTextField* sub = [self labelWithText:[NSString stringWithFormat:@"%@ · %lu 个词语 · 每个词读两遍",
                                                                     S(_currentUnitName),
                                                                     (unsigned long)_currentWords.size()]
                                     frame:NSMakeRect(24, 610, 900, 22)
                                      font:[NSFont systemFontOfSize:14]
                                     color:YWDDim()];
    [page addSubview:sub];

    std::string code =
        "#include <iostream>\n#include <string>\n#include <vector>\n\n"
        "int main() {\n    std::vector<std::string> words = {\n";
    for (std::size_t i = 0; i < _currentWords.size(); ++i) {
        code += "        \"" + escapeCpp(_currentWords[i]) + "\"";
        if (i + 1 < _currentWords.size()) code += ",";
        code += "\n";
    }
    code +=
        "    };\n"
        "    std::cout << words.size() << \" words ready\\n\";\n"
        "    return 0;\n"
        "}\n";

    NSScrollView* codeScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(24, 170, kWindowW - 48, 420)];
    codeScroll.hasVerticalScroller = YES;
    codeScroll.autohidesScrollers = YES;
    codeScroll.drawsBackground = YES;
    codeScroll.backgroundColor = YWDCodeBG();
    codeScroll.wantsLayer = YES;
    codeScroll.layer.cornerRadius = 12;
    codeScroll.layer.borderWidth = 1;
    codeScroll.layer.borderColor = YWDBorder().CGColor;
    [page addSubview:codeScroll];

    NSTextView* codeView = [[NSTextView alloc] initWithFrame:codeScroll.bounds];
    codeView.editable = NO;
    codeView.selectable = YES;
    codeView.richText = NO;
    codeView.font = [NSFont monospacedSystemFontOfSize:14 weight:NSFontWeightRegular];
    codeView.textColor = YWDCodeText();
    codeView.backgroundColor = YWDCodeBG();
    codeView.string = S(code);
    codeView.textContainerInset = NSMakeSize(14, 14);
    codeScroll.documentView = codeView;

    NSButton* print = [self buttonWithTitle:@"打印听写纸"
                                      frame:NSMakeRect(24, 100, 140, 38)
                                     action:@selector(printSheet)];
    [page addSubview:print];
    NSButton* run = [self buttonWithTitle:@"运行（开始听写）"
                                    frame:NSMakeRect(180, 100, 200, 38)
                                   action:@selector(runTask)];
    run.bezelColor = YWDAccent();
    [page addSubview:run];
    NSButton* back = [self buttonWithTitle:@"返回地图"
                                     frame:NSMakeRect(396, 100, 120, 38)
                                    action:@selector(showMapAction)];
    [page addSubview:back];

    NSTextField* note = [self labelWithText:@"“运行”只是开始任务，不会编译上面的代码。"
                                      frame:NSMakeRect(24, 62, 800, 20)
                                       font:[NSFont systemFontOfSize:12]
                                      color:YWDDim()];
    [page addSubview:note];

    [self setPage:page];
    [self.audio playBGM];
    [self showMascotMessage:@"准备好了就点“运行（开始听写）”，每个词会读两遍。"];
}

- (void)printSheet {
    NSError* error = nil;
    NSString* dir = YWDEnsureSubdirectory(@"print");
    NSString* title = [NSString stringWithFormat:@"%@ · 听写纸", S(_currentLevelLabel)];
    NSString* subtitle = [NSString stringWithFormat:@"%@ · 方块探险者", S(_currentUnitName)];
    NSString* path = [self.pdf generateSheetForTitle:title
                                            subtitle:subtitle
                                           wordCount:(NSInteger)_currentWords.size()
                                         toDirectory:dir
                                               error:&error];
    if (path.length == 0) {
        NSAlert* alert = [[NSAlert alloc] init];
        alert.messageText = @"生成听写纸失败";
        alert.informativeText = error.localizedDescription ?: @"请稍后重试";
        [alert runModal];
        return;
    }
    [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:path]];
}

- (void)runTask {
    [self showDictation];
}

#pragma mark - Dictation

- (void)showDictation {
    [self stopDictation];
    [self.audio stopBGM];
    if (_currentWords.empty()) {
        [self showMap];
        return;
    }
    _dictationIndex = 0;
    self.paused = NO;

    NSView* page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kPageH)];
    NSTextField* title = [self labelWithText:[NSString stringWithFormat:@"听写中 · %@", S(_currentLevelLabel)]
                                       frame:NSMakeRect(24, 630, 900, 30)
                                        font:[NSFont systemFontOfSize:24 weight:NSFontWeightBold]
                                       color:YWDText()];
    [page addSubview:title];

    NSTextField* hint = [self labelWithText:@"请准备好纸和笔 · 看屏幕中间的拼音写词语 · 每个词读两遍"
                                      frame:NSMakeRect(24, 600, 1000, 22)
                                       font:[NSFont systemFontOfSize:14]
                                      color:YWDDim()];
    [page addSubview:hint];

    self.dictationProgressLabel = [self labelWithText:@"第 1 个 / 共 ? 个"
                                                frame:NSMakeRect(24, 548, 500, 30)
                                                 font:[NSFont monospacedSystemFontOfSize:21 weight:NSFontWeightBold]
                                                color:YWDYellow()];
    [page addSubview:self.dictationProgressLabel];

    self.dictationProgress = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(24, 520, 680, 12)];
    self.dictationProgress.style = NSProgressIndicatorStyleBar;
    self.dictationProgress.indeterminate = NO;
    self.dictationProgress.minValue = 0;
    self.dictationProgress.maxValue = (double)_currentWords.size();
    self.dictationProgress.doubleValue = 0;
    [page addSubview:self.dictationProgress];

    self.dictationPinyinLabel = [self labelWithText:@"拼音准备中…"
                                              frame:NSMakeRect(24, 400, kWindowW - 48, 100)
                                               font:[NSFont systemFontOfSize:64 weight:NSFontWeightBold]
                                              color:YWDAccent()];
    self.dictationPinyinLabel.alignment = NSTextAlignmentCenter;
    self.dictationPinyinLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [page addSubview:self.dictationPinyinLabel];

    self.dictationStatusLabel = [self labelWithText:@"正在准备语音…"
                                              frame:NSMakeRect(24, 368, 800, 24)
                                               font:[NSFont systemFontOfSize:16 weight:NSFontWeightMedium]
                                              color:YWDText()];
    [page addSubview:self.dictationStatusLabel];

    NSButton* replay = [self buttonWithTitle:@"重播"
                                       frame:NSMakeRect(24, 306, 110, 40)
                                      action:@selector(replayWord)];
    [page addSubview:replay];
    self.pauseButton = [self buttonWithTitle:@"暂停"
                                       frame:NSMakeRect(146, 306, 110, 40)
                                      action:@selector(togglePause)];
    [page addSubview:self.pauseButton];
    NSButton* skip = [self buttonWithTitle:@"跳过"
                                     frame:NSMakeRect(268, 306, 110, 40)
                                    action:@selector(skipWord)];
    [page addSubview:skip];
    NSButton* finish = [self buttonWithTitle:@"完成听写 → 拍照评分"
                                       frame:NSMakeRect(400, 306, 240, 40)
                                      action:@selector(finishDictation)];
    finish.bezelColor = YWDAccent();
    [page addSubview:finish];

    NSTextField* note = [self labelWithText:@"屏幕上只显示拼音，不显示汉字答案；听不清可以按“重播”。"
                                      frame:NSMakeRect(24, 258, 900, 20)
                                       font:[NSFont systemFontOfSize:12]
                                      color:YWDDim()];
    [page addSubview:note];

    [self setPage:page];
    _dictationPage = page;
    [self showMascotMessage:@"拼音会显示在屏幕中间，听不清就按“重播”。"];

    std::vector<std::string> words = _currentWords;
    TtsService* tts = self.tts;
    __weak MainViewController* weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        for (const auto& word : words) {
            [tts prepareWord:S(word) error:nil];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf startDictation];
        });
    });
}

- (void)startDictation {
    if (_dictationPage == nil || _dictationPage != self.currentPage) {
        return;
    }
    _dictationIndex = 0;
    self.paused = NO;
    [self playCurrentWord];
}

- (void)playCurrentWord {
    [self cancelDictationTimers];
    [self.tts stop];
    if (_dictationIndex >= static_cast<NSInteger>(_currentWords.size())) {
        [self finishDictation];
        return;
    }
    const std::string word = _currentWords[static_cast<std::size_t>(_dictationIndex)];
    self.dictationPinyinLabel.stringValue = YWDPinyinForWord(S(word));
    self.dictationProgressLabel.stringValue =
        [NSString stringWithFormat:@"第 %ld 个 / 共 %lu 个",
                                   (long)(_dictationIndex + 1),
                                   (unsigned long)_currentWords.size()];
    self.dictationProgress.doubleValue = (double)(_dictationIndex + 1);
    self.dictationStatusLabel.stringValue =
        [NSString stringWithFormat:@"正在读第 %ld 个词…", (long)(_dictationIndex + 1)];

    NSError* error = nil;
    NSString* path = [self.tts prepareWord:S(word) error:&error];
    if (path.length == 0) {
        self.dictationStatusLabel.stringValue = @"语音不可用，8 秒后自动下一个";
        __weak MainViewController* weakSelf = self;
        _advanceTimer = [NSTimer scheduledTimerWithTimeInterval:8.0
                                                        repeats:NO
                                                          block:^(NSTimer* timer) {
            MainViewController* s = weakSelf;
            if (s && !s.paused) [s advanceWord];
        }];
        return;
    }

    NSTimeInterval duration = [self.tts playFile:path error:&error];
    if (duration < 0.05) duration = 0.8;
    __weak MainViewController* weakSelf = self;
    _secondPlayTimer = [NSTimer scheduledTimerWithTimeInterval:duration + 1.5
                                                       repeats:NO
                                                         block:^(NSTimer* timer) {
        MainViewController* s = weakSelf;
        if (s && !s.paused) {
            [s.tts playFile:path error:nil];
        }
    }];
    _advanceTimer = [NSTimer scheduledTimerWithTimeInterval:duration + 1.5 + duration + 7.0
                                                    repeats:NO
                                                      block:^(NSTimer* timer) {
        MainViewController* s = weakSelf;
        if (s && !s.paused) [s advanceWord];
    }];
}

- (void)replayWord {
    [self playCurrentWord];
}

- (void)advanceWord {
    [self cancelDictationTimers];
    [self.tts stop];
    _dictationIndex++;
    if (_dictationIndex >= static_cast<NSInteger>(_currentWords.size())) {
        [self finishDictation];
    } else {
        [self playCurrentWord];
    }
}

- (void)skipWord {
    [self advanceWord];
}

- (void)togglePause {
    if (self.paused) {
        self.paused = NO;
        self.pauseButton.title = @"暂停";
        [self playCurrentWord];
    } else {
        self.paused = YES;
        [self cancelDictationTimers];
        [self.tts stop];
        self.pauseButton.title = @"继续";
        self.dictationStatusLabel.stringValue = @"已暂停 · 拼音保留在屏幕上";
        [self showMascotMessage:@"休息一下，点“继续”接着听。"];
    }
}

- (void)finishDictation {
    [self stopDictation];
    [self showPhoto];
}

#pragma mark - Photo / scoring

- (void)showPhoto {
    [self stopDictation];
    [self.audio stopBGM];
    _currentImagePath = nil;
    [_photoRows removeAllObjects];

    NSView* page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kPageH)];
    NSTextField* title = [self labelWithText:[NSString stringWithFormat:@"拍照评分 · %@", S(_currentLevelLabel)]
                                       frame:NSMakeRect(24, 655, 900, 30)
                                        font:[NSFont systemFontOfSize:24 weight:NSFontWeightBold]
                                       color:YWDText()];
    [page addSubview:title];

    NSTextField* hint = [self labelWithText:@"请把听写纸放在光线均匀处，正上方拍摄；也可以导入照片。"
                                      frame:NSMakeRect(24, 625, 1000, 22)
                                       font:[NSFont systemFontOfSize:14]
                                      color:YWDDim()];
    [page addSubview:hint];

    self.cameraPopup = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(24, 585, 300, 30)
                                                   pullsDown:NO];
    [self.cameraPopup addItemWithTitle:@"默认摄像头"];
    self.cameraPopup.lastItem.tag = 0;
    [page addSubview:self.cameraPopup];

    NSButton* take = [self buttonWithTitle:@"拍照"
                                     frame:NSMakeRect(334, 582, 80, 34)
                                    action:@selector(takePhoto)];
    [page addSubview:take];
    NSButton* import = [self buttonWithTitle:@"导入图片"
                                       frame:NSMakeRect(422, 582, 100, 34)
                                      action:@selector(importPhoto)];
    [page addSubview:import];
    self.analyzeButton = [self buttonWithTitle:@"开始分析"
                                         frame:NSMakeRect(530, 582, 110, 34)
                                        action:@selector(analyzePhoto)];
    self.analyzeButton.enabled = NO;
    [page addSubview:self.analyzeButton];
    NSButton* deletePhoto = [self buttonWithTitle:@"删除照片"
                                            frame:NSMakeRect(650, 582, 100, 34)
                                           action:@selector(deletePhoto)];
    [page addSubview:deletePhoto];

    self.photoStatusLabel = [self labelWithText:@"尚未选择图片"
                                          frame:NSMakeRect(24, 552, 1000, 22)
                                           font:[NSFont systemFontOfSize:13]
                                          color:YWDDim()];
    [page addSubview:self.photoStatusLabel];

    self.photoImageView = [[NSImageView alloc] initWithFrame:NSMakeRect(24, 150, 520, 388)];
    self.photoImageView.imageScaling = NSImageScaleProportionallyUpOrDown;
    self.photoImageView.wantsLayer = YES;
    self.photoImageView.layer.backgroundColor =
        [NSColor colorWithSRGBRed:0.937 green:0.965 blue:0.992 alpha:1.0].CGColor;
    self.photoImageView.layer.cornerRadius = 12;
    self.photoImageView.layer.borderWidth = 1;
    self.photoImageView.layer.borderColor = YWDBorder().CGColor;
    [page addSubview:self.photoImageView];

    self.resultScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(560, 150, 516, 388)];
    self.resultScroll.hasVerticalScroller = YES;
    self.resultScroll.drawsBackground = NO;
    self.resultScroll.autohidesScrollers = YES;
    [page addSubview:self.resultScroll];
    self.resultDoc = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 500, 100)];
    self.resultScroll.documentView = self.resultDoc;

    self.confirmButton = [self buttonWithTitle:@"确认并结算"
                                         frame:NSMakeRect(560, 96, 150, 40)
                                        action:@selector(confirmPhotoResults)];
    self.confirmButton.enabled = NO;
    self.confirmButton.bezelColor = YWDAccent();
    [page addSubview:self.confirmButton];

    NSButton* all = [self buttonWithTitle:@"全部正确"
                                    frame:NSMakeRect(722, 96, 110, 40)
                                   action:@selector(markAllCorrect)];
    [page addSubview:all];
    NSButton* manual = [self buttonWithTitle:@"手动勾选"
                                       frame:NSMakeRect(844, 96, 110, 40)
                                      action:@selector(manualRows)];
    [page addSubview:manual];
    NSButton* back = [self buttonWithTitle:@"返回地图"
                                     frame:NSMakeRect(966, 96, 110, 40)
                                    action:@selector(showMapAction)];
    [page addSubview:back];

    [self setPage:page];
    _photoPage = page;
    [self showMascotMessage:@"把纸放正、光线均匀，拍清楚更容易识别。"];
    [self loadCameraDevices];
}

- (void)loadCameraDevices {
    __weak MainViewController* weakSelf = self;
    CameraService* cameras = self.cameras;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSArray<CameraDevice*>* devices = [cameras listDevices];
        dispatch_async(dispatch_get_main_queue(), ^{
            MainViewController* s = weakSelf;
            if (!s || s->_photoPage != s.currentPage) return;
            s->_cameraDevices = devices;
            [s.cameraPopup removeAllItems];
            if (devices.count == 0) {
                [s.cameraPopup addItemWithTitle:@"默认摄像头"];
                s.cameraPopup.lastItem.tag = 0;
            } else {
                for (CameraDevice* d in devices) {
                    [s.cameraPopup addItemWithTitle:d.name];
                    s.cameraPopup.lastItem.tag = d.index;
                }
            }
        });
    });
}

- (void)takePhoto {
    NSInteger index = self.cameraPopup.selectedItem.tag;
    NSString* name = [NSString stringWithFormat:@"capture-%@.jpg", NSUUID.UUID.UUIDString];
    NSString* path = [YWDEnsureSubdirectory(@"photos") stringByAppendingPathComponent:name];
    self.photoStatusLabel.stringValue = @"拍照中…请保持纸张完整入镜";
    self.analyzeButton.enabled = NO;
    __weak MainViewController* weakSelf = self;
    CameraService* cameras = self.cameras;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError* error = nil;
        BOOL ok = [cameras captureWithDeviceIndex:index toPath:path error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            MainViewController* s = weakSelf;
            if (!s) return;
            if (ok) {
                [s loadPhotoAtPath:path];
            } else {
                [s alert:@"拍照失败" message:error.localizedDescription ?: @"请检查摄像头权限或改用导入图片"];
            }
        });
    });
}

- (void)importPhoto {
    NSOpenPanel* panel = [NSOpenPanel openPanel];
    panel.allowedContentTypes = @[UTTypeJPEG, UTTypePNG, UTTypeHEIC];
    panel.canChooseDirectories = NO;
    panel.allowsMultipleSelection = NO;
    __weak MainViewController* weakSelf = self;
    [panel beginSheetModalForWindow:self.view.window completionHandler:^(NSModalResponse result) {
        if (result == NSModalResponseOK && panel.URL.path.length > 0) {
            [weakSelf loadPhotoAtPath:panel.URL.path];
        }
    }];
}

- (void)loadPhotoAtPath:(NSString*)path {
    NSImage* image = [[NSImage alloc] initWithContentsOfFile:path];
    if (!image) {
        [self alert:@"无法读取图片" message:@"请换一张 JPG/PNG/HEIC 图片"];
        return;
    }
    _currentImagePath = path;
    self.photoImageView.image = image;
    self.photoStatusLabel.stringValue = @"照片已加载，点击“开始分析”（本地 Vision，不联网）";
    self.analyzeButton.enabled = YES;
    self.confirmButton.enabled = NO;
}

- (void)analyzePhoto {
    if (_currentImagePath.length == 0) {
        [self alert:@"还没有图片" message:@"请先拍照或导入图片"];
        return;
    }
    self.analyzeButton.enabled = NO;
    self.confirmButton.enabled = NO;
    self.photoStatusLabel.stringValue = @"识别中…（Apple Vision 本地 OCR）";
    [self.resultDoc.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];

    NSString* path = _currentImagePath;
    std::vector<std::string> words = _currentWords;
    VisionOcrService* ocr = self.ocr;
    __weak MainViewController* weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError* error = nil;
        auto lines = [ocr recognizeLinesAtPath:path error:&error];
        auto matches = alignWords(words, lines);
        NSString* message = error.localizedDescription;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf buildRowsFromMatches:matches message:message];
        });
    });
}

- (void)buildRowsFromMatches:(const std::vector<WordMatch>&)matches
                     message:(NSString*)message {
    if (_photoPage != self.currentPage) return;
    [_photoRows removeAllObjects];
    [self.resultDoc.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];

    std::vector<WordMatch> fallback;
    if (matches.size() != _currentWords.size()) {
        fallback.reserve(_currentWords.size());
        for (const auto& w : _currentWords) {
            WordMatch m;
            m.expected = w;
            m.status = MatchStatus::Unclear;
            fallback.push_back(m);
        }
    }
    const std::vector<WordMatch>& source = fallback.empty() ? matches : fallback;

    const CGFloat rowH = 56;
    const CGFloat width = 500;
    const CGFloat height = std::max<CGFloat>(80, rowH * (CGFloat)source.size() + 10);
    self.resultDoc.frame = NSMakeRect(0, 0, width, height);

    for (std::size_t i = 0; i < source.size(); ++i) {
        const WordMatch& m = source[i];
        const CGFloat y = height - (CGFloat)(i + 1) * rowH - 4;
        NSView* row = [[NSView alloc] initWithFrame:NSMakeRect(0, y, width, rowH - 4)];
        [self.resultDoc addSubview:row];

        NSTextField* idx = [self labelWithText:[NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)]
                                         frame:NSMakeRect(0, 12, 28, 22)
                                          font:[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightMedium]
                                         color:YWDDim()];
        [row addSubview:idx];

        NSTextField* expected = [self labelWithText:S(m.expected)
                                              frame:NSMakeRect(30, 12, 120, 22)
                                               font:[NSFont systemFontOfSize:16 weight:NSFontWeightSemibold]
                                              color:YWDText()];
        [row addSubview:expected];

        NSString* recog = m.recognized.empty() ? @"—" : S(m.recognized);
        NSTextField* recognized = [self labelWithText:recog
                                                frame:NSMakeRect(150, 12, 170, 22)
                                                 font:[NSFont systemFontOfSize:14]
                                                color:(m.status == MatchStatus::Wrong ? YWDRed() : YWDDim())];
        [row addSubview:recognized];

        NSSegmentedControl* seg = [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(320, 8, 180, 28)];
        seg.segmentCount = 3;
        [seg setLabel:@"正确" forSegment:0];
        [seg setLabel:@"错误" forSegment:1];
        [seg setLabel:@"待确认" forSegment:2];
        [seg setWidth:55 forSegment:0];
        [seg setWidth:55 forSegment:1];
        [seg setWidth:65 forSegment:2];
        seg.trackingMode = NSSegmentSwitchTrackingSelectOne;
        seg.target = self;
        seg.action = @selector(rowStatusChanged:);
        seg.selectedSegment = (NSInteger)m.status;
        seg.tag = (NSInteger)i;
        [row addSubview:seg];

        PhotoRow* pr = [[PhotoRow alloc] init];
        pr.expected = S(m.expected);
        pr.recognized = recog;
        pr.status = (NSInteger)m.status;
        pr.control = seg;
        [_photoRows addObject:pr];
    }

    self.resultScroll.documentView = self.resultDoc;
    self.analyzeButton.enabled = YES;
    self.confirmButton.enabled = (_photoRows.count > 0);
    if (message.length > 0) {
        self.photoStatusLabel.stringValue =
            [NSString stringWithFormat:@"识别完成（提示：%@），请逐词确认", message];
    } else if (source.empty() || _photoRows.count == 0) {
        self.photoStatusLabel.stringValue = @"没有识别到文字，请手动勾选";
    } else {
        self.photoStatusLabel.stringValue = @"识别完成，请逐词确认后结算";
    }
}

- (void)deletePhoto {
    if (_currentImagePath.length == 0) {
        self.photoStatusLabel.stringValue = @"当前没有可删除的照片";
        return;
    }
    [[NSFileManager defaultManager] removeItemAtPath:_currentImagePath error:nil];
    _currentImagePath = nil;
    self.photoImageView.image = nil;
    [_photoRows removeAllObjects];
    [self.resultDoc.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    self.analyzeButton.enabled = NO;
    self.confirmButton.enabled = NO;
    self.photoStatusLabel.stringValue = @"照片已删除；其他历史照片请到 Finder 手动清理";
}

- (void)manualRows {
    std::vector<WordMatch> matches;
    matches.reserve(_currentWords.size());
    for (const auto& w : _currentWords) {
        WordMatch m;
        m.expected = w;
        m.status = MatchStatus::Unclear;
        matches.push_back(m);
    }
    [self buildRowsFromMatches:matches message:nil];
    self.photoStatusLabel.stringValue = @"手动模式：请逐词选择正确 / 错误 / 待确认";
}

- (void)rowStatusChanged:(NSSegmentedControl*)sender {
    NSInteger idx = sender.tag;
    if (idx < 0 || idx >= (NSInteger)_photoRows.count) return;
    _photoRows[(NSUInteger)idx].status = sender.selectedSegment;
}

- (void)markAllCorrect {
    for (PhotoRow* row in _photoRows) {
        row.status = 0;
        row.control.selectedSegment = 0;
    }
}

- (void)confirmPhotoResults {
    if (_photoRows.count == 0) {
        [self alert:@"还没有结果" message:@"请先分析或手动勾选"];
        return;
    }

    RoundSummary summary;
    summary.total = (int)_photoRows.count;
    std::vector<MatchStatus> statuses;
    statuses.reserve(_photoRows.count);
    for (PhotoRow* row in _photoRows) {
        if (row.status == 0) {
            summary.correct++;
            statuses.push_back(MatchStatus::Correct);
        } else if (row.status == 1) {
            summary.wrong++;
            statuses.push_back(MatchStatus::Wrong);
        } else {
            summary.unclear++;
            statuses.push_back(MatchStatus::Unclear);
        }
    }
    summary.maxCombo = maxCombo(statuses);

    const double accuracy = summary.total > 0
        ? (double)summary.correct / (double)summary.total : 0.0;
    double previousBest = 0.0;
    int previousStars = 0;
    if (!_isReview) {
        auto bit = _profile.bestAccuracy.find(_currentLevelId);
        if (bit != _profile.bestAccuracy.end()) previousBest = bit->second;
        auto sit = _profile.stars.find(_currentLevelId);
        if (sit != _profile.stars.end()) previousStars = sit->second;
    }
    const bool alreadyThree = previousStars >= 3;
    Reward reward = computeReward(summary, previousBest, alreadyThree);

    const int today = todayDayNumber();
    for (PhotoRow* row in _photoRows) {
        const std::string word = SS(row.expected);
        WordStat& stat = _profile.words[word];
        stat.attempts++;
        if (row.status == 0) {
            stat.correct++;
            auto u = applyReview(true, stat.box, today);
            stat.box = u.box;
            stat.nextReviewDay = u.nextReviewDay;
        } else if (row.status == 1) {
            stat.wrong++;
            auto u = applyReview(false, stat.box, today);
            stat.box = u.box;
            stat.nextReviewDay = u.nextReviewDay;
        } else {
            stat.nextReviewDay = today + 1;
        }
    }

    _profile.xp += reward.xp;
    _profile.coins += reward.coins;
    if (!_isReview) {
        _profile.stars[_currentLevelId] = std::max(previousStars, reward.stars);
        _profile.bestAccuracy[_currentLevelId] = std::max(previousBest, accuracy);
    }

    SessionRecord record;
    record.levelId = _isReview ? "review" : _currentLevelId;
    record.date = todayIsoDate();
    record.total = summary.total;
    record.correct = summary.correct;
    record.wrong = summary.wrong;
    record.unclear = summary.unclear;
    record.stars = reward.stars;
    _profile.sessions.push_back(record);
    [self.store saveProfile:_profile];
    [self updateStats];

    _lastReward = reward;
    _lastSummary = summary;
    _lastLevelId = _isReview ? "review" : _currentLevelId;
    _lastPraise = [self praiseForRows];
    _lastSuggestion = [self suggestionForRows];

    [self showResult];
}

- (NSString*)praiseForRows {
    NSString* firstCorrect = nil;
    for (PhotoRow* row in _photoRows) {
        if (row.status != 0) continue;
        if (!firstCorrect) firstCorrect = row.expected;
        const WordMeta* meta = _book.metaFor(SS(row.expected));
        if (meta && (meta->risk == "高" || meta->difficulty == "较难")) {
            return [NSString stringWithFormat:@"“%@”这个高难度词你也写对了，真稳！", row.expected];
        }
    }
    if (firstCorrect) {
        return [NSString stringWithFormat:@"“%@”写得很稳，继续保持！", firstCorrect];
    }
    return @"今天把词语都听完了，这本身就是进步。";
}

- (NSString*)suggestionForRows {
    for (PhotoRow* row in _photoRows) {
        if (row.status == 0) continue;
        const WordMeta* meta = _book.metaFor(SS(row.expected));
        if (meta && !meta->analysis.empty()) {
            return [NSString stringWithFormat:@"下次可以注意：%@", S(meta->analysis)];
        }
        return [NSString stringWithFormat:@"“%@”再检查一下字的结构，下次会更稳。", row.expected];
    }
    return @"保持这个节奏，明天挑战下一关吧。";
}

#pragma mark - Result

- (void)showResult {
    NSView* page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kPageH)];
    NSTextField* title = [self labelWithText:@"任务结算"
                                       frame:NSMakeRect(24, 650, 500, 30)
                                        font:[NSFont systemFontOfSize:24 weight:NSFontWeightBold]
                                       color:YWDText()];
    [page addSubview:title];

    NSTextField* stars = [self labelWithText:starsText(_lastReward.stars)
                                       frame:NSMakeRect(24, 560, 600, 70)
                                        font:[NSFont systemFontOfSize:58 weight:NSFontWeightBold]
                                       color:YWDYellow()];
    [page addSubview:stars];

    NSTextField* stats = [self labelWithText:[NSString stringWithFormat:
        @"+%d XP    +%d 能量币    最高连击 ×%d    答对 %d / %d",
        _lastReward.xp, _lastReward.coins, _lastReward.combo,
        _lastSummary.correct, _lastSummary.total]
                                      frame:NSMakeRect(24, 510, 900, 30)
                                       font:[NSFont monospacedSystemFontOfSize:17 weight:NSFontWeightMedium]
                                      color:YWDAccent()];
    [page addSubview:stats];

    NSTextField* praise = [self labelWithText:_lastPraise ?: @""
                                        frame:NSMakeRect(24, 430, 1000, 60)
                                         font:[NSFont systemFontOfSize:19 weight:NSFontWeightSemibold]
                                        color:YWDText()];
    praise.lineBreakMode = NSLineBreakByWordWrapping;
    praise.maximumNumberOfLines = 2;
    [page addSubview:praise];

    NSTextField* suggestion = [self labelWithText:_lastSuggestion ?: @""
                                           frame:NSMakeRect(24, 360, 1000, 60)
                                            font:[NSFont systemFontOfSize:15]
                                           color:YWDDim()];
    suggestion.lineBreakMode = NSLineBreakByWordWrapping;
    suggestion.maximumNumberOfLines = 2;
    [page addSubview:suggestion];

    NSButton* next = [self buttonWithTitle:@"下一关"
                                     frame:NSMakeRect(24, 260, 120, 40)
                                    action:@selector(nextLevel)];
    next.bezelColor = YWDAccent();
    [page addSubview:next];
    NSButton* retry = [self buttonWithTitle:@"再来一次"
                                      frame:NSMakeRect(156, 260, 120, 40)
                                     action:@selector(retryLevel)];
    [page addSubview:retry];
    NSButton* errors = [self buttonWithTitle:@"看错词本"
                                       frame:NSMakeRect(288, 260, 120, 40)
                                      action:@selector(showErrorsAction)];
    [page addSubview:errors];
    NSButton* map = [self buttonWithTitle:@"回地图"
                                    frame:NSMakeRect(420, 260, 120, 40)
                                   action:@selector(showMapAction)];
    [page addSubview:map];

    NSTextField* note = [self labelWithText:@"继续闯关，能量会越来越多！"
                                      frame:NSMakeRect(24, 200, 900, 20)
                                       font:[NSFont systemFontOfSize:12]
                                      color:YWDDim()];
    [page addSubview:note];

    [self.audio playSFX:(_lastReward.stars >= 3 ? @"levelup" : @"correct")];
    [self setPage:page];
    [self.audio playBGM];
    [self showMascotMessage:(_lastReward.stars >= 3
        ? @"三星通关！方块能量满格，太稳了！"
        : @"写完就是进步，看看下次怎么更稳。")];
}

- (void)nextLevel {
    if (_lastLevelId == "review") {
        [self showMap];
        return;
    }
    for (std::size_t i = 0; i < _lessonRefs.size(); ++i) {
        const Unit& u = _book.units[static_cast<std::size_t>(_lessonRefs[i].unitIndex)];
        const Section& s = u.sections[static_cast<std::size_t>(_lessonRefs[i].sectionIndex)];
        const std::string levelId = std::to_string(u.unit) + "-" + std::to_string(_lessonRefs[i].sectionIndex);
        if (levelId == _lastLevelId) {
            std::size_t next = i + 1;
            if (next < _lessonRefs.size()) {
                NSButton* fake = [[NSButton alloc] init];
                fake.tag = (NSInteger)next;
                [self lessonTapped:fake];
            } else {
                [self showMap];
            }
            return;
        }
    }
    [self showMap];
}

- (void)retryLevel {
    if (_isReview) {
        [self startReview];
        return;
    }
    for (std::size_t i = 0; i < _lessonRefs.size(); ++i) {
        const Unit& u = _book.units[static_cast<std::size_t>(_lessonRefs[i].unitIndex)];
        const std::string levelId = std::to_string(u.unit) + "-" + std::to_string(_lessonRefs[i].sectionIndex);
        if (levelId == _lastLevelId) {
            NSButton* fake = [[NSButton alloc] init];
            fake.tag = (NSInteger)i;
            [self lessonTapped:fake];
            return;
        }
    }
    [self showMap];
}

#pragma mark - Error notebook

- (void)showErrors {
    [self stopDictation];
    NSView* page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kPageH)];
    NSTextField* title = [self labelWithText:@"错词本"
                                       frame:NSMakeRect(24, 645, 500, 30)
                                        font:[NSFont systemFontOfSize:24 weight:NSFontWeightBold]
                                       color:YWDText()];
    [page addSubview:title];

    std::vector<std::pair<std::string, WordStat>> errors;
    for (const auto& [word, stat] : _profile.words) {
        if (stat.wrong > 0) errors.emplace_back(word, stat);
    }
    std::sort(errors.begin(), errors.end(), [](const auto& a, const auto& b) {
        return a.second.wrong > b.second.wrong;
    });

    NSScrollView* scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(24, 150, kWindowW - 48, 470)];
    scroll.hasVerticalScroller = YES;
    scroll.drawsBackground = NO;
    scroll.autohidesScrollers = YES;
    [page addSubview:scroll];

    const CGFloat height = std::max<CGFloat>(80, errors.size() * 44 + 10);
    NSView* doc = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW - 80, height)];
    scroll.documentView = doc;

    if (errors.empty()) {
        NSTextField* empty = [self labelWithText:@"还没有错词，先去闯一关吧。"
                                           frame:NSMakeRect(0, height - 40, 600, 24)
                                            font:[NSFont systemFontOfSize:16]
                                           color:YWDDim()];
        [doc addSubview:empty];
    } else {
        for (std::size_t i = 0; i < errors.size(); ++i) {
            const auto& [word, stat] = errors[i];
            const CGFloat y = height - (CGFloat)(i + 1) * 44;
            NSTextField* label = [self labelWithText:
                [NSString stringWithFormat:@"%@   错 %d 次   Box %d", S(word), stat.wrong, stat.box]
                                              frame:NSMakeRect(0, y + 10, 500, 24)
                                               font:[NSFont systemFontOfSize:16 weight:NSFontWeightMedium]
                                              color:YWDText()];
            [doc addSubview:label];
            const WordMeta* meta = _book.metaFor(word);
            if (meta && !meta->analysis.empty()) {
                NSTextField* tip = [self labelWithText:S(meta->analysis)
                                                frame:NSMakeRect(320, y + 10, 620, 24)
                                                 font:[NSFont systemFontOfSize:12]
                                                color:YWDDim()];
                [doc addSubview:tip];
            }
        }
    }

    NSButton* review = [self buttonWithTitle:@"开始复习"
                                       frame:NSMakeRect(24, 92, 140, 40)
                                      action:@selector(startReview)];
    review.bezelColor = YWDAccent();
    [page addSubview:review];
    NSButton* back = [self buttonWithTitle:@"回地图"
                                     frame:NSMakeRect(180, 92, 120, 40)
                                    action:@selector(showMapAction)];
    [page addSubview:back];

    [self setPage:page];
    [self.audio playBGM];
    [self showMascotMessage:(errors.empty()
        ? @"还没有错词，先去闯一关吧！"
        : @"这些词再见面就会变简单，先复习一遍吧。")];
}

- (void)startReview {
    std::vector<std::pair<std::string, WordStat>> errors;
    for (const auto& [word, stat] : _profile.words) {
        if (stat.wrong > 0) errors.emplace_back(word, stat);
    }
    std::sort(errors.begin(), errors.end(), [](const auto& a, const auto& b) {
        return a.second.wrong > b.second.wrong;
    });
    if (errors.empty()) {
        [self alert:@"还没有错词" message:@"先去闯一关，错词会自动进入这里。"];
        return;
    }
    _currentWords.clear();
    _currentMetas.clear();
    _currentLevelId = "review";
    _currentLevelLabel = "错词复习";
    _currentUnitName = "错词本";
    _isReview = YES;
    for (std::size_t i = 0; i < errors.size() && i < 10; ++i) {
        _currentWords.push_back(errors[i].first);
        const WordMeta* meta = _book.metaFor(errors[i].first);
        if (meta) {
            _currentMetas.push_back(*meta);
        } else {
            WordMeta fallback;
            fallback.word = errors[i].first;
            _currentMetas.push_back(fallback);
        }
    }
    [self showDictation];
}

#pragma mark - Helpers

- (void)ywd_smokeTestPages {
    [self showMap];
    if (!_lessonRefs.empty()) {
        NSButton* fake = [[NSButton alloc] init];
        fake.tag = 0;
        [self lessonTapped:fake];
    }
    [self showPhoto];
    [self manualRows];
    [self showErrors];
    [self showMap];
    NSLog(@"UI smoke pages: map/briefing/photo/manual/errors/map built");
}

- (void)alert:(NSString*)title message:(NSString*)message {
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = title ?: @"提示";
    alert.informativeText = message ?: @"";
    [alert runModal];
}

@end
