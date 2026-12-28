#import "MainViewController.h"

#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#include <algorithm>
#include <cmath>
#include <string>
#include <vector>

#include "BriefingCode.h"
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
#import "SettingsStore.h"
#import "PhotoService.h"
#import "TtsService.h"
#import "VisionOcrService.h"
#import "VoiceProfiles.h"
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

@interface MainViewController () <NSTextFieldDelegate> {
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
    NSTimer* _thirdPlayTimer;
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
    AppSettings* _settings;
}

@property (nonatomic, strong) ProgressStore* store;
@property (nonatomic, strong) SettingsStore* settingsStore;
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
@property (nonatomic, strong) NSButton* soundCheckbox;
@property (nonatomic, strong) NSButton* musicCheckbox;

@property (nonatomic, strong) NSSlider* settingsRateSlider;
@property (nonatomic, strong) NSSlider* settingsPitchSlider;
@property (nonatomic, strong) NSSlider* settingsWaitSlider;
@property (nonatomic, strong) NSSlider* settingsVoiceVolumeSlider;
@property (nonatomic, strong) NSSlider* settingsBgmVolumeSlider;
@property (nonatomic, strong) NSSlider* settingsSfxVolumeSlider;
@property (nonatomic, strong) NSTextField* settingsRateValue;
@property (nonatomic, strong) NSTextField* settingsPitchValue;
@property (nonatomic, strong) NSTextField* settingsWaitValue;
@property (nonatomic, strong) NSTextField* settingsVoiceVolumeValue;
@property (nonatomic, strong) NSTextField* settingsBgmVolumeValue;
@property (nonatomic, strong) NSTextField* settingsSfxVolumeValue;
@property (nonatomic, strong) NSSegmentedControl* settingsRepeatsControl;
@property (nonatomic, strong) NSSegmentedControl* settingsVoiceProfileControl;
@property (nonatomic, strong) NSTextField* settingsProxyField;
@property (nonatomic, strong) NSButton* settingsPrewarmButton;
@property (nonatomic, strong) NSButton* settingsGatewayEnabledCheckbox;
@property (nonatomic, strong) NSTextField* settingsGatewayURLField;
@property (nonatomic, strong) NSPopUpButton* settingsGatewayVoicePopup;
@property (nonatomic, strong) NSButton* settingsGatewayProbeButton;
@property (nonatomic, strong) NSButton* settingsGatewayPreviewButton;
@property (nonatomic, strong) NSButton* settingsGatewayPrewarmButton;
@property (nonatomic, strong) NSSlider* settingsGatewayRateSlider;
@property (nonatomic, strong) NSTextField* settingsGatewayRateValue;
@property (nonatomic, strong) NSTextField* settingsGatewayStatus;
@property (nonatomic) BOOL gatewayPrewarmRunning;
@property (nonatomic) NSInteger gatewayPrewarmDone;
@property (nonatomic) NSInteger gatewayPrewarmTotal;
@property (nonatomic) NSInteger gatewayPrewarmFailed;
@property (nonatomic, strong) NSTask* prewarmTask;
@property (nonatomic, copy) NSString* prewarmBuffer;
@property (nonatomic, copy) NSString* prewarmLastError;
@property (nonatomic, copy) NSString* prewarmProfile;
@property (nonatomic) NSInteger prewarmKeyRate;
@property (nonatomic) NSInteger prewarmKeyPitch;
@property (nonatomic) BOOL prewarmRunning;
@property (nonatomic, strong) NSButton* settingsVoiceCheckbox;
@property (nonatomic, strong) NSButton* settingsSfxCheckbox;
@property (nonatomic, strong) NSButton* settingsMusicCheckbox;
@property (nonatomic, strong) NSButton* settingsFocusCheckbox;
@property (nonatomic, strong) NSButton* settingsEdgeCacheCheckbox;
@property (nonatomic, strong) NSTextField* settingsPreviewStatus;
@property (nonatomic, strong) NSTextField* settingsDataStatus;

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
    self.settingsStore = [[SettingsStore alloc] initWithDirectory:YWDAppSupportDirectory()];
    _settings = [self.settingsStore loadSettings];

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
    [self applySettings];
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

    NSButton* map = [self buttonWithTitle:@"词汇表"
                                    frame:NSMakeRect(712, 16, 78, 32)
                                   action:@selector(showMapAction)];
    [header addSubview:map];
    NSButton* errors = [self buttonWithTitle:@"错词本"
                                       frame:NSMakeRect(798, 16, 80, 32)
                                      action:@selector(showErrorsAction)];
    [header addSubview:errors];
    self.soundCheckbox = [NSButton checkboxWithTitle:@"声音"
                                              target:self
                                              action:@selector(toggleSound:)];
    self.soundCheckbox.frame = NSMakeRect(886, 22, 75, 22);
    self.soundCheckbox.state =
        (_settings.voiceEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    [header addSubview:self.soundCheckbox];

    self.musicCheckbox = [NSButton checkboxWithTitle:@"音乐"
                                              target:self
                                              action:@selector(toggleMusic:)];
    self.musicCheckbox.frame = NSMakeRect(963, 22, 62, 22);
    self.musicCheckbox.state =
        (_settings.musicEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    [header addSubview:self.musicCheckbox];

    NSButton* settings = [self buttonWithTitle:@"设置"
                                         frame:NSMakeRect(1032, 16, 56, 32)
                                        action:@selector(showSettingsAction)];
    [header addSubview:settings];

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
    if (message.length == 0 || _settings.focusMode) return;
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
    _settings.voiceEnabled = on;
    _settings.sfxEnabled = on;
    [self persistAndApplySettings];
}

- (void)toggleMusic:(NSButton*)sender {
    const BOOL on = (sender.state == NSControlStateValueOn);
    _settings.musicEnabled = on;
    [self persistAndApplySettings];
    if (on && !_settings.focusMode &&
        _dictationPage != self.currentPage &&
        _photoPage != self.currentPage) {
        [self.audio playBGM];
    }
}

#pragma mark - Settings

- (void)applySettings {
    [_settings clampToValidRange];
    self.tts.muted = !_settings.voiceEnabled;
    self.tts.speechRate = _settings.speechRate;
    self.tts.pitchBase = _settings.pitchBase;
    self.tts.volume = _settings.voiceVolume;
    self.tts.cacheEnabled = _settings.edgeTtsCacheEnabled;
    self.tts.voiceProfile = _settings.voiceProfile;
    self.tts.gatewayEnabled = _settings.lanTtsEnabled;
    self.tts.gatewayBaseURL = _settings.lanTtsBaseURL;
    self.tts.gatewayVoice = _settings.lanTtsVoice;

    const BOOL focus = _settings.focusMode;
    self.audio.musicEnabled = _settings.musicEnabled && !focus;
    self.audio.sfxEnabled = _settings.sfxEnabled && !focus;
    self.audio.bgmVolume = _settings.bgmVolume;
    self.audio.sfxVolume = _settings.sfxVolume;

    self.mascot.hidden = focus;
    if (focus) {
        self.mascotBubble.hidden = YES;
        [_mascotHideTimer invalidate];
    }

    self.soundCheckbox.state =
        (_settings.voiceEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    self.musicCheckbox.state =
        (_settings.musicEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    [self syncSettingsControls];
    [self refreshSettingsLabels];
}

- (void)persistAndApplySettings {
    [_settings clampToValidRange];
    NSError* error = nil;
    if (![self.settingsStore saveSettings:_settings error:&error]) {
        NSLog(@"save settings failed: %@", error.localizedDescription);
        if (self.settingsDataStatus) {
            self.settingsDataStatus.stringValue =
                [NSString stringWithFormat:@"保存失败：%@", error.localizedDescription ?: @"未知错误"];
        }
    }
    [self applySettings];
}

- (void)syncSettingsControls {
    if (!self.settingsRateSlider) return;
    self.settingsRateSlider.doubleValue = _settings.speechRate;
    self.settingsPitchSlider.doubleValue = _settings.pitchBase;
    self.settingsWaitSlider.doubleValue = _settings.waitSeconds;
    self.settingsVoiceVolumeSlider.doubleValue = _settings.voiceVolume;
    self.settingsBgmVolumeSlider.doubleValue = _settings.bgmVolume;
    self.settingsSfxVolumeSlider.doubleValue = _settings.sfxVolume;
    self.settingsRepeatsControl.selectedSegment = _settings.repeats - 1;
    if (self.settingsVoiceProfileControl) {
        self.settingsVoiceProfileControl.selectedSegment =
            [self segmentForVoiceProfile:_settings.voiceProfile];
    }
    if (self.settingsProxyField) {
        self.settingsProxyField.stringValue = _settings.ttsProxy ?: @"";
    }
    if (self.settingsGatewayEnabledCheckbox) {
        self.settingsGatewayEnabledCheckbox.state =
            (_settings.lanTtsEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    }
    if (self.settingsGatewayURLField) {
        self.settingsGatewayURLField.stringValue = _settings.lanTtsBaseURL ?: @"";
    }
    if (self.settingsGatewayVoicePopup) {
        [self selectGatewayVoice:_settings.lanTtsVoice];
    }
    if (self.settingsGatewayRateSlider) {
        self.settingsGatewayRateSlider.doubleValue = _settings.speechRate;
    }
    self.settingsVoiceCheckbox.state =
        (_settings.voiceEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    self.settingsSfxCheckbox.state =
        (_settings.sfxEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    self.settingsMusicCheckbox.state =
        (_settings.musicEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    self.settingsFocusCheckbox.state =
        (_settings.focusMode ? NSControlStateValueOn : NSControlStateValueOff);
    self.settingsEdgeCacheCheckbox.state =
        (_settings.edgeTtsCacheEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    [self refreshPrewarmStatus];
}

- (void)refreshSettingsLabels {
    if (!self.settingsRateValue) return;
    self.settingsRateValue.stringValue =
        [NSString stringWithFormat:@"%ld 字/分", (long)_settings.speechRate];
    if (self.settingsGatewayRateValue) {
        self.settingsGatewayRateValue.stringValue = [NSString stringWithFormat:
            @"%ld 字/分 · 时长系数 %.2f",
            (long)_settings.speechRate,
            [TtsService gatewayDurationFactorForRate:_settings.speechRate]];
    }
    self.settingsPitchValue.stringValue =
        [NSString stringWithFormat:@"%ld", (long)_settings.pitchBase];
    self.settingsWaitValue.stringValue =
        [NSString stringWithFormat:@"%.0f 秒", _settings.waitSeconds];
    self.settingsVoiceVolumeValue.stringValue =
        [NSString stringWithFormat:@"%d%%", (int)lround(_settings.voiceVolume * 100.0)];
    self.settingsBgmVolumeValue.stringValue =
        [NSString stringWithFormat:@"%d%%", (int)lround(_settings.bgmVolume * 100.0)];
    self.settingsSfxVolumeValue.stringValue =
        [NSString stringWithFormat:@"%d%%", (int)lround(_settings.sfxVolume * 100.0)];
}

- (void)collectSettingsFromControls {
    if (!self.settingsRateSlider) return;
    _settings.speechRate = (NSInteger)lround(self.settingsRateSlider.doubleValue);
    _settings.pitchBase = (NSInteger)lround(self.settingsPitchSlider.doubleValue);
    _settings.waitSeconds = self.settingsWaitSlider.doubleValue;
    _settings.voiceVolume = self.settingsVoiceVolumeSlider.doubleValue;
    _settings.bgmVolume = self.settingsBgmVolumeSlider.doubleValue;
    _settings.sfxVolume = self.settingsSfxVolumeSlider.doubleValue;
    _settings.repeats = self.settingsRepeatsControl.selectedSegment + 1;
    if (self.settingsVoiceProfileControl) {
        _settings.voiceProfile =
            [self voiceProfileForSegment:self.settingsVoiceProfileControl.selectedSegment];
    }
    if (self.settingsProxyField) {
        _settings.ttsProxy = [self.settingsProxyField.stringValue
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if (self.settingsGatewayEnabledCheckbox) {
        _settings.lanTtsEnabled =
            (self.settingsGatewayEnabledCheckbox.state == NSControlStateValueOn);
    }
    if (self.settingsGatewayURLField) {
        _settings.lanTtsBaseURL = [self.settingsGatewayURLField.stringValue
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    if (self.settingsGatewayVoicePopup) {
        NSString* voice = self.settingsGatewayVoicePopup.selectedItem.representedObject;
        if ([voice isKindOfClass:[NSString class]] && voice.length > 0) {
            _settings.lanTtsVoice = voice;
        }
    }
    _settings.voiceEnabled = (self.settingsVoiceCheckbox.state == NSControlStateValueOn);
    _settings.sfxEnabled = (self.settingsSfxCheckbox.state == NSControlStateValueOn);
    _settings.musicEnabled = (self.settingsMusicCheckbox.state == NSControlStateValueOn);
    _settings.focusMode = (self.settingsFocusCheckbox.state == NSControlStateValueOn);
    _settings.edgeTtsCacheEnabled =
        (self.settingsEdgeCacheCheckbox.state == NSControlStateValueOn);
    [_settings clampToValidRange];
}

- (void)settingsControlChanged:(id)sender {
    // The speech rate has two sliders (语音 card and local TTS card). Keep
    // them in sync before collecting so dragging either one wins.
    if (sender == self.settingsGatewayRateSlider && self.settingsRateSlider) {
        self.settingsRateSlider.doubleValue = self.settingsGatewayRateSlider.doubleValue;
    } else if (sender == self.settingsRateSlider && self.settingsGatewayRateSlider) {
        self.settingsGatewayRateSlider.doubleValue = self.settingsRateSlider.doubleValue;
    }
    [self collectSettingsFromControls];
    [self persistAndApplySettings];
}

- (void)showSettingsAction {
    if (_dictationPage == self.currentPage) {
        NSAlert* alert = [[NSAlert alloc] init];
        alert.messageText = @"打开设置会结束当前听写";
        alert.informativeText = @"已听写的词语不会保留进度，确定要离开吗？";
        [alert addButtonWithTitle:@"打开设置"];
        [alert addButtonWithTitle:@"继续听写"];
        if ([alert runModal] != NSAlertFirstButtonReturn) return;
    }
    [self showSettings];
}

- (NSSlider*)settingsSliderWithFrame:(NSRect)frame
                                 min:(double)min
                                 max:(double)max
                               value:(double)value
                                 tag:(NSInteger)tag {
    NSSlider* slider = [[NSSlider alloc] initWithFrame:frame];
    slider.minValue = min;
    slider.maxValue = max;
    slider.doubleValue = value;
    slider.continuous = NO;
    slider.tag = tag;
    slider.target = self;
    slider.action = @selector(settingsControlChanged:);
    return slider;
}

- (void)showSettings {
    [self stopDictation];
    [self.audio stopBGM];

    NSView* page = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, kWindowW, kPageH)];
    NSTextField* title = [self labelWithText:@"设置 · 小葵的基地控制台"
                                       frame:NSMakeRect(24, 648, 700, 30)
                                        font:[NSFont systemFontOfSize:24 weight:NSFontWeightBold]
                                       color:YWDText()];
    [page addSubview:title];
    NSTextField* subtitle = [self labelWithText:@"修改后立即生效并自动保存；所有数据只留在本机；局域网网关仅在启用后访问，“预热语音包”需点击确认。"
                                          frame:NSMakeRect(24, 620, 1000, 22)
                                           font:[NSFont systemFontOfSize:13]
                                          color:YWDDim()];
    [page addSubview:subtitle];

    NSScrollView* scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(24, 80, 1052, 528)];
    scroll.hasVerticalScroller = YES;
    scroll.autohidesScrollers = YES;
    scroll.drawsBackground = NO;
    [page addSubview:scroll];

    const CGFloat docW = 1016;
    const CGFloat docH = 1060;
    NSView* doc = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, docW, docH)];
    scroll.documentView = doc;

    // 局域网语音（可选）
    NSView* gatewayCard = [self cardWithFrame:NSMakeRect(0, 800, docW, 240)];
    [doc addSubview:gatewayCard];
    [gatewayCard addSubview:[self labelWithText:@"本地（局域网内部）语音服务"
                                         frame:NSMakeRect(20, 210, 420, 24)
                                          font:[NSFont systemFontOfSize:18 weight:NSFontWeightBold]
                                         color:YWDAccent()]];

    self.settingsGatewayEnabledCheckbox =
        [NSButton checkboxWithTitle:@"启用局域网 TTS 网关（优先于 EdgeTTS / 本机音色，连不上时自动回退）"
                             target:self
                             action:@selector(settingsControlChanged:)];
    self.settingsGatewayEnabledCheckbox.state =
        (_settings.lanTtsEnabled ? NSControlStateValueOn : NSControlStateValueOff);
    self.settingsGatewayEnabledCheckbox.frame = NSMakeRect(20, 180, 900, 22);
    [gatewayCard addSubview:self.settingsGatewayEnabledCheckbox];

    [gatewayCard addSubview:[self labelWithText:@"地址"
                                         frame:NSMakeRect(20, 148, 40, 22)
                                          font:[NSFont systemFontOfSize:14]
                                         color:YWDText()]];
    self.settingsGatewayURLField = [[NSTextField alloc] initWithFrame:NSMakeRect(70, 144, 290, 26)];
    self.settingsGatewayURLField.placeholderString = @"http://192.168.50.249:8080";
    self.settingsGatewayURLField.font = [NSFont systemFontOfSize:13];
    self.settingsGatewayURLField.delegate = self;
    self.settingsGatewayURLField.target = self;
    self.settingsGatewayURLField.action = @selector(settingsControlChanged:);
    [gatewayCard addSubview:self.settingsGatewayURLField];

    self.settingsGatewayProbeButton = [self buttonWithTitle:@"检测服务"
                                                      frame:NSMakeRect(370, 140, 100, 32)
                                                     action:@selector(probeGateway)];
    [gatewayCard addSubview:self.settingsGatewayProbeButton];

    self.settingsGatewayPreviewButton = [self buttonWithTitle:@"试听语音"
                                                       frame:NSMakeRect(480, 140, 100, 32)
                                                      action:@selector(previewGatewayVoice)];
    [gatewayCard addSubview:self.settingsGatewayPreviewButton];

    [gatewayCard addSubview:[self labelWithText:@"音色"
                                         frame:NSMakeRect(596, 148, 40, 22)
                                          font:[NSFont systemFontOfSize:14]
                                         color:YWDText()]];
    self.settingsGatewayVoicePopup =
        [[NSPopUpButton alloc] initWithFrame:NSMakeRect(640, 142, 180, 30) pullsDown:NO];
    self.settingsGatewayVoicePopup.font = [NSFont systemFontOfSize:13];
    for (NSString* voice in YWDGatewayVoiceIDs()) {
        NSString* title = [NSString stringWithFormat:@"%@（%@）",
                                     YWDGatewayVoiceDisplayName(voice), voice];
        NSMenuItem* item = [[NSMenuItem alloc] initWithTitle:title
                                                      action:nil
                                               keyEquivalent:@""];
        item.representedObject = voice;
        [self.settingsGatewayVoicePopup.menu addItem:item];
    }
    self.settingsGatewayVoicePopup.target = self;
    self.settingsGatewayVoicePopup.action = @selector(settingsControlChanged:);
    [gatewayCard addSubview:self.settingsGatewayVoicePopup];

    self.settingsGatewayPrewarmButton = [self buttonWithTitle:@"预热局域网语音包"
                                                        frame:NSMakeRect(830, 140, 166, 32)
                                                       action:@selector(prewarmGatewayVoicePack)];
    [gatewayCard addSubview:self.settingsGatewayPrewarmButton];

    [gatewayCard addSubview:[self labelWithText:@"语速"
                                         frame:NSMakeRect(20, 100, 40, 22)
                                          font:[NSFont systemFontOfSize:14]
                                         color:YWDText()]];
    self.settingsGatewayRateSlider =
        [self settingsSliderWithFrame:NSMakeRect(130, 96, 300, 24)
                                  min:100
                                  max:220
                                value:_settings.speechRate
                                  tag:7];
    [gatewayCard addSubview:self.settingsGatewayRateSlider];
    self.settingsGatewayRateValue =
        [self labelWithText:@""
                      frame:NSMakeRect(450, 96, 300, 22)
                       font:[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightMedium]
                      color:YWDDim()];
    [gatewayCard addSubview:self.settingsGatewayRateValue];
    [gatewayCard addSubview:[self labelWithText:@"音高：网关不支持（不生效）"
                                         frame:NSMakeRect(760, 96, 236, 22)
                                          font:[NSFont systemFontOfSize:12]
                                         color:YWDDim()]];

    self.settingsGatewayStatus = [self labelWithText:@""
                                               frame:NSMakeRect(20, 52, 976, 30)
                                                font:[NSFont systemFontOfSize:12]
                                               color:YWDDim()];
    self.settingsGatewayStatus.lineBreakMode = NSLineBreakByTruncatingTail;
    [gatewayCard addSubview:self.settingsGatewayStatus];

    [gatewayCard addSubview:[self labelWithText:
        @"语速与“语音→语速”共用，按 duration_factor 换算（113→1.28 更慢，145→1.00）；音高不生效；未缓存词条实时请求，失败回退本地。"
                                              frame:NSMakeRect(20, 16, 976, 20)
                                               font:[NSFont systemFontOfSize:12]
                                              color:YWDDim()]];

    // 语音
    NSView* voiceCard = [self cardWithFrame:NSMakeRect(0, 490, docW, 310)];
    [doc addSubview:voiceCard];
    NSTextField* voiceTitle = [self labelWithText:@"语音"
                                           frame:NSMakeRect(20, 272, 200, 24)
                                            font:[NSFont systemFontOfSize:18 weight:NSFontWeightBold]
                                           color:YWDAccent()];
    [voiceCard addSubview:voiceTitle];

    NSButton* preview = [self buttonWithTitle:@"试听语音"
                                        frame:NSMakeRect(820, 266, 160, 32)
                                       action:@selector(previewVoice)];
    [voiceCard addSubview:preview];

    self.settingsPrewarmButton = [self buttonWithTitle:@"预热 EdgeTTS 语音包"
                                                 frame:NSMakeRect(636, 266, 174, 32)
                                                action:@selector(prewarmVoicePack)];
    [voiceCard addSubview:self.settingsPrewarmButton];

    self.settingsPreviewStatus = [self labelWithText:@""
                                               frame:NSMakeRect(20, 240, 980, 20)
                                                font:[NSFont systemFontOfSize:12]
                                               color:YWDDim()];
    [voiceCard addSubview:self.settingsPreviewStatus];

    [voiceCard addSubview:[self labelWithText:@"音色"
                                       frame:NSMakeRect(20, 204, 100, 22)
                                        font:[NSFont systemFontOfSize:14]
                                       color:YWDText()]];
    self.settingsVoiceProfileControl =
        [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(130, 200, 300, 28)];
    self.settingsVoiceProfileControl.segmentCount = 3;
    [self.settingsVoiceProfileControl setLabel:@"小艺·女童" forSegment:0];
    [self.settingsVoiceProfileControl setLabel:@"云夏·男童" forSegment:1];
    [self.settingsVoiceProfileControl setLabel:@"晓晓·温柔" forSegment:2];
    for (NSInteger i = 0; i < 3; ++i) {
        [self.settingsVoiceProfileControl setWidth:98 forSegment:i];
    }
    self.settingsVoiceProfileControl.trackingMode = NSSegmentSwitchTrackingSelectOne;
    self.settingsVoiceProfileControl.selectedSegment =
        [self segmentForVoiceProfile:_settings.voiceProfile];
    self.settingsVoiceProfileControl.target = self;
    self.settingsVoiceProfileControl.action = @selector(settingsControlChanged:);
    [voiceCard addSubview:self.settingsVoiceProfileControl];

    [voiceCard addSubview:[self labelWithText:@"代理"
                                       frame:NSMakeRect(450, 204, 40, 22)
                                        font:[NSFont systemFontOfSize:14]
                                       color:YWDText()]];
    self.settingsProxyField = [[NSTextField alloc] initWithFrame:NSMakeRect(494, 200, 280, 26)];
    self.settingsProxyField.placeholderString = @"http://127.0.0.1:9098（可留空）";
    self.settingsProxyField.font = [NSFont systemFontOfSize:13];
    self.settingsProxyField.delegate = self;
    self.settingsProxyField.target = self;
    self.settingsProxyField.action = @selector(settingsControlChanged:);
    [voiceCard addSubview:self.settingsProxyField];

    self.settingsRateSlider = [self settingsSliderWithFrame:NSMakeRect(130, 160, 300, 24)
                                                        min:100 max:220
                                                      value:_settings.speechRate
                                                        tag:1];
    self.settingsPitchSlider = [self settingsSliderWithFrame:NSMakeRect(130, 122, 300, 24)
                                                         min:30 max:80
                                                       value:_settings.pitchBase
                                                         tag:2];
    self.settingsWaitSlider = [self settingsSliderWithFrame:NSMakeRect(130, 46, 300, 24)
                                                        min:3 max:15
                                                      value:_settings.waitSeconds
                                                        tag:3];
    self.settingsVoiceVolumeSlider =
        [self settingsSliderWithFrame:NSMakeRect(130, 8, 300, 24)
                                  min:0 max:1
                                value:_settings.voiceVolume
                                  tag:4];
    for (NSSlider* slider in @[self.settingsRateSlider, self.settingsPitchSlider,
                               self.settingsWaitSlider, self.settingsVoiceVolumeSlider]) {
        [voiceCard addSubview:slider];
    }

    [voiceCard addSubview:[self labelWithText:@"语速"
                                       frame:NSMakeRect(20, 160, 100, 22)
                                        font:[NSFont systemFontOfSize:14]
                                       color:YWDText()]];
    [voiceCard addSubview:[self labelWithText:@"音高"
                                       frame:NSMakeRect(20, 122, 100, 22)
                                        font:[NSFont systemFontOfSize:14]
                                       color:YWDText()]];
    [voiceCard addSubview:[self labelWithText:@"重复次数"
                                       frame:NSMakeRect(20, 84, 100, 22)
                                        font:[NSFont systemFontOfSize:14]
                                       color:YWDText()]];
    [voiceCard addSubview:[self labelWithText:@"等待时间"
                                       frame:NSMakeRect(20, 46, 100, 22)
                                        font:[NSFont systemFontOfSize:14]
                                       color:YWDText()]];
    [voiceCard addSubview:[self labelWithText:@"语音音量"
                                       frame:NSMakeRect(20, 8, 100, 22)
                                        font:[NSFont systemFontOfSize:14]
                                       color:YWDText()]];

    self.settingsRepeatsControl =
        [[NSSegmentedControl alloc] initWithFrame:NSMakeRect(130, 80, 180, 28)];
    self.settingsRepeatsControl.segmentCount = 3;
    [self.settingsRepeatsControl setLabel:@"1 遍" forSegment:0];
    [self.settingsRepeatsControl setLabel:@"2 遍" forSegment:1];
    [self.settingsRepeatsControl setLabel:@"3 遍" forSegment:2];
    for (NSInteger i = 0; i < 3; ++i) {
        [self.settingsRepeatsControl setWidth:58 forSegment:i];
    }
    self.settingsRepeatsControl.trackingMode = NSSegmentSwitchTrackingSelectOne;
    self.settingsRepeatsControl.selectedSegment = _settings.repeats - 1;
    self.settingsRepeatsControl.target = self;
    self.settingsRepeatsControl.action = @selector(settingsControlChanged:);
    [voiceCard addSubview:self.settingsRepeatsControl];

    self.settingsRateValue = [self labelWithText:@"" frame:NSMakeRect(450, 160, 140, 22)
                                           font:[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightMedium]
                                          color:YWDDim()];
    self.settingsPitchValue = [self labelWithText:@"" frame:NSMakeRect(450, 122, 140, 22)
                                            font:[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightMedium]
                                           color:YWDDim()];
    self.settingsWaitValue = [self labelWithText:@"" frame:NSMakeRect(450, 46, 140, 22)
                                           font:[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightMedium]
                                          color:YWDDim()];
    self.settingsVoiceVolumeValue = [self labelWithText:@"" frame:NSMakeRect(450, 8, 140, 22)
                                                   font:[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightMedium]
                                                  color:YWDDim()];
    for (NSTextField* label in @[self.settingsRateValue, self.settingsPitchValue,
                                 self.settingsWaitValue, self.settingsVoiceVolumeValue]) {
        [voiceCard addSubview:label];
    }

    // 音频
    NSView* audioCard = [self cardWithFrame:NSMakeRect(0, 328, docW, 150)];
    [doc addSubview:audioCard];
    [audioCard addSubview:[self labelWithText:@"音频"
                                        frame:NSMakeRect(20, 112, 200, 24)
                                         font:[NSFont systemFontOfSize:18 weight:NSFontWeightBold]
                                        color:YWDAccent()]];

    self.settingsBgmVolumeSlider =
        [self settingsSliderWithFrame:NSMakeRect(130, 72, 300, 24)
                                  min:0 max:1
                                value:_settings.bgmVolume
                                  tag:5];
    self.settingsSfxVolumeSlider =
        [self settingsSliderWithFrame:NSMakeRect(130, 34, 300, 24)
                                  min:0 max:1
                                value:_settings.sfxVolume
                                  tag:6];
    [audioCard addSubview:self.settingsBgmVolumeSlider];
    [audioCard addSubview:self.settingsSfxVolumeSlider];
    [audioCard addSubview:[self labelWithText:@"背景音乐"
                                        frame:NSMakeRect(20, 72, 100, 22)
                                         font:[NSFont systemFontOfSize:14]
                                        color:YWDText()]];
    [audioCard addSubview:[self labelWithText:@"音效"
                                        frame:NSMakeRect(20, 34, 100, 22)
                                         font:[NSFont systemFontOfSize:14]
                                        color:YWDText()]];
    self.settingsBgmVolumeValue = [self labelWithText:@"" frame:NSMakeRect(450, 72, 100, 22)
                                                  font:[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightMedium]
                                                 color:YWDDim()];
    self.settingsSfxVolumeValue = [self labelWithText:@"" frame:NSMakeRect(450, 34, 100, 22)
                                                  font:[NSFont monospacedSystemFontOfSize:13 weight:NSFontWeightMedium]
                                                 color:YWDDim()];
    [audioCard addSubview:self.settingsBgmVolumeValue];
    [audioCard addSubview:self.settingsSfxVolumeValue];

    self.settingsVoiceCheckbox = [NSButton checkboxWithTitle:@"语音"
                                                       target:self
                                                       action:@selector(settingsControlChanged:)];
    self.settingsVoiceCheckbox.frame = NSMakeRect(560, 70, 70, 22);
    self.settingsSfxCheckbox = [NSButton checkboxWithTitle:@"音效"
                                                     target:self
                                                     action:@selector(settingsControlChanged:)];
    self.settingsSfxCheckbox.frame = NSMakeRect(640, 70, 70, 22);
    self.settingsMusicCheckbox = [NSButton checkboxWithTitle:@"音乐"
                                                       target:self
                                                       action:@selector(settingsControlChanged:)];
    self.settingsMusicCheckbox.frame = NSMakeRect(720, 70, 70, 22);
    [audioCard addSubview:self.settingsVoiceCheckbox];
    [audioCard addSubview:self.settingsSfxCheckbox];
    [audioCard addSubview:self.settingsMusicCheckbox];

    // 体验
    NSView* experienceCard = [self cardWithFrame:NSMakeRect(0, 206, docW, 110)];
    [doc addSubview:experienceCard];
    [experienceCard addSubview:[self labelWithText:@"体验"
                                              frame:NSMakeRect(20, 72, 200, 24)
                                               font:[NSFont systemFontOfSize:18 weight:NSFontWeightBold]
                                              color:YWDAccent()]];
    self.settingsFocusCheckbox = [NSButton checkboxWithTitle:@"专注模式（隐藏吉祥物，暂停音乐/音效，保留语音）"
                                                       target:self
                                                       action:@selector(settingsControlChanged:)];
    self.settingsFocusCheckbox.frame = NSMakeRect(20, 38, 600, 22);
    [experienceCard addSubview:self.settingsFocusCheckbox];
    [experienceCard addSubview:[self labelWithText:@"主题：浅蓝科技（当前版本）；更多皮肤与专注配色在后续版本开放。"
                                             frame:NSMakeRect(20, 10, 760, 20)
                                              font:[NSFont systemFontOfSize:12]
                                             color:YWDDim()]];

    // 数据
    NSView* dataCard = [self cardWithFrame:NSMakeRect(0, 34, docW, 160)];
    [doc addSubview:dataCard];
    [dataCard addSubview:[self labelWithText:@"数据"
                                        frame:NSMakeRect(20, 126, 200, 24)
                                         font:[NSFont systemFontOfSize:18 weight:NSFontWeightBold]
                                        color:YWDAccent()]];

    NSTextField* dataPath = [self labelWithText:YWDAppSupportDirectory()
                                         frame:NSMakeRect(20, 94, 960, 20)
                                          font:[NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightRegular]
                                         color:YWDDim()];
    dataPath.selectable = YES;
    dataPath.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [dataCard addSubview:dataPath];

    NSButton* open = [self buttonWithTitle:@"打开数据目录"
                                     frame:NSMakeRect(20, 52, 130, 32)
                                    action:@selector(openDataFolder)];
    [dataCard addSubview:open];
    NSButton* cleanPhotos = [self buttonWithTitle:@"清理照片"
                                            frame:NSMakeRect(158, 52, 100, 32)
                                           action:@selector(cleanPhotos)];
    [dataCard addSubview:cleanPhotos];
    NSButton* cleanTts = [self buttonWithTitle:@"清理语音缓存"
                                         frame:NSMakeRect(266, 52, 130, 32)
                                        action:@selector(cleanTtsCache)];
    [dataCard addSubview:cleanTts];
    NSButton* reset = [self buttonWithTitle:@"恢复默认设置"
                                      frame:NSMakeRect(404, 52, 130, 32)
                                     action:@selector(resetSettings)];
    [dataCard addSubview:reset];

    self.settingsDataStatus = [self labelWithText:@""
                                             frame:NSMakeRect(550, 58, 440, 20)
                                              font:[NSFont systemFontOfSize:12]
                                             color:YWDDim()];
    [dataCard addSubview:self.settingsDataStatus];

    self.settingsEdgeCacheCheckbox =
        [NSButton checkboxWithTitle:@"使用预生成 EdgeTTS 语音包（未预热时回退本机 Tingting）"
                             target:self
                             action:@selector(settingsControlChanged:)];
    self.settingsEdgeCacheCheckbox.frame = NSMakeRect(20, 18, 500, 22);
    [dataCard addSubview:self.settingsEdgeCacheCheckbox];

    [scroll.contentView scrollToPoint:NSMakePoint(0, MAX(0, docH - scroll.contentView.bounds.size.height))];
    [scroll reflectScrolledClipView:scroll.contentView];

    NSButton* back = [self buttonWithTitle:@"返回词汇表"
                                     frame:NSMakeRect(24, 24, 120, 40)
                                    action:@selector(showMapAction)];
    [page addSubview:back];
    [page addSubview:[self labelWithText:@"设置只保存在本机；清理操作不可撤销。"
                                   frame:NSMakeRect(160, 34, 600, 20)
                                    font:[NSFont systemFontOfSize:12]
                                   color:YWDDim()]];

    [self setPage:page];
    [self syncSettingsControls];
    [self refreshSettingsLabels];
}

- (void)previewVoice {
    if (!_settings.voiceEnabled) {
        if (self.settingsPreviewStatus) {
            self.settingsPreviewStatus.stringValue = @"语音已关闭：请先在“音频”中勾选“语音”。";
        }
        return;
    }
    if (self.settingsPreviewStatus) {
        self.settingsPreviewStatus.stringValue = @"正在生成试听…";
    }
    NSError* error = nil;
    NSString* path = [self.tts prepareWord:@"奇观" error:&error];
    if (path.length == 0) {
        if (self.settingsPreviewStatus) {
            self.settingsPreviewStatus.stringValue =
                [NSString stringWithFormat:@"试听失败：%@", error.localizedDescription ?: @"语音不可用"];
        }
        return;
    }
    [self.tts playFile:path error:nil];
    if (self.settingsPreviewStatus) {
        NSString* gatewayPath = [self.tts gatewayCachedPathForWord:@"奇观"];
        BOOL usedGateway = gatewayPath && [path isEqualToString:gatewayPath];
        NSString* voiceLabel = usedGateway
            ? [@"局域网·" stringByAppendingString:YWDGatewayVoiceDisplayName(_settings.lanTtsVoice)]
            : YWDVoiceProfileDisplayName(_settings.voiceProfile);
        self.settingsPreviewStatus.stringValue =
            [NSString stringWithFormat:@"正在试听“奇观” · %@ · 语速 %ld · 音高 %ld",
                                       voiceLabel,
                                       (long)_settings.speechRate,
                                       (long)_settings.pitchBase];
    }
}

#pragma mark - Voice prewarm

- (NSInteger)segmentForVoiceProfile:(NSString*)profile {
    if ([profile isEqualToString:@"yunxia"]) return 1;
    if ([profile isEqualToString:@"xiaoxiao"]) return 2;
    return 0;
}

- (NSString*)voiceProfileForSegment:(NSInteger)segment {
    if (segment == 1) return @"yunxia";
    if (segment == 2) return @"xiaoxiao";
    return @"xiaoyi";
}

- (void)selectGatewayVoice:(NSString*)voice {
    if (!self.settingsGatewayVoicePopup) return;
    voice = YWDNormalizedGatewayVoice(voice);
    NSMenuItem* match = nil;
    for (NSMenuItem* item in self.settingsGatewayVoicePopup.menu.itemArray) {
        if ([item.representedObject isEqual:voice]) {
            match = item;
            break;
        }
    }
    if (!match) {
        // A voice registered on the gateway but not in the static list.
        match = [[NSMenuItem alloc] initWithTitle:
                     [NSString stringWithFormat:@"%@（%@）",
                                               YWDGatewayVoiceDisplayName(voice), voice]
                                          action:nil
                                   keyEquivalent:@""];
        match.representedObject = voice;
        [self.settingsGatewayVoicePopup.menu addItem:match];
    }
    [self.settingsGatewayVoicePopup selectItem:match];
}

- (void)controlTextDidEndEditing:(NSNotification*)notification {
    if (notification.object == self.settingsProxyField ||
        notification.object == self.settingsGatewayURLField) {
        [self collectSettingsFromControls];
        [self persistAndApplySettings];
    }
}

- (void)countPrewarmedWords:(NSInteger*)have
                     total:(NSInteger*)total
                   profile:(NSString*)profile
                      rate:(NSInteger)rate
                     pitch:(NSInteger)pitch {
    NSInteger cached = 0;
    NSInteger count = 0;
    NSString* dir = YWDEnsureSubdirectory(@"tts");
    NSFileManager* fm = [NSFileManager defaultManager];
    NSMutableSet<NSString*>* seen = [NSMutableSet set];
    for (const auto& unit : _book.units) {
        for (const auto& section : unit.sections) {
            for (const auto& word : section.words) {
                NSString* text = [NSString stringWithUTF8String:word.c_str()];
                if (text.length == 0 || [seen containsObject:text]) continue;
                [seen addObject:text];
                ++count;
                NSString* key = [TtsService edgeCacheKeyForWord:text
                                                        profile:profile
                                                           rate:rate
                                                          pitch:pitch];
                NSString* path = [dir stringByAppendingPathComponent:
                                          [key stringByAppendingString:@".wav"]];
                if ([fm fileExistsAtPath:path]) ++cached;
            }
        }
    }
    if (have) *have = cached;
    if (total) *total = count;
}

- (void)countPrewarmedWords:(NSInteger*)have total:(NSInteger*)total {
    [self countPrewarmedWords:have
                        total:total
                      profile:_settings.voiceProfile
                         rate:_settings.speechRate
                        pitch:_settings.pitchBase];
}

- (void)countGatewayPrewarmedWords:(NSInteger*)have
                             total:(NSInteger*)total
                              voice:(NSString*)voice
                               rate:(NSInteger)rate
                              pitch:(NSInteger)pitch {
    NSInteger cached = 0;
    NSInteger count = 0;
    NSString* dir = YWDEnsureSubdirectory(@"tts");
    NSFileManager* fm = [NSFileManager defaultManager];
    NSMutableSet<NSString*>* seen = [NSMutableSet set];
    for (const auto& unit : _book.units) {
        for (const auto& section : unit.sections) {
            for (const auto& word : section.words) {
                NSString* text = [NSString stringWithUTF8String:word.c_str()];
                if (text.length == 0 || [seen containsObject:text]) continue;
                [seen addObject:text];
                ++count;
                NSString* key = [TtsService gatewayCacheKeyForWord:text
                                                             voice:voice
                                                              rate:rate
                                                             pitch:pitch];
                NSString* path = [dir stringByAppendingPathComponent:
                                          [key stringByAppendingString:@".wav"]];
                if ([fm fileExistsAtPath:path]) ++cached;
            }
        }
    }
    if (have) *have = cached;
    if (total) *total = count;
}

- (void)refreshPrewarmStatus {
    if (!self.settingsPreviewStatus) return;
    if (self.settingsPrewarmButton) self.settingsPrewarmButton.enabled = !self.prewarmRunning;
    if (self.settingsGatewayPrewarmButton) {
        self.settingsGatewayPrewarmButton.enabled = !self.gatewayPrewarmRunning;
    }
    if (self.prewarmRunning) {
        if (self.settingsPreviewStatus.stringValue.length == 0) {
            self.settingsPreviewStatus.stringValue = @"EdgeTTS 语音包正在预热中…（可继续使用其他页面）";
        }
        return;
    }

    NSInteger have = 0;
    NSInteger total = 0;
    if (_settings.lanTtsEnabled || self.gatewayPrewarmRunning) {
        [self countGatewayPrewarmedWords:&have
                                   total:&total
                                    voice:_settings.lanTtsVoice
                                     rate:_settings.speechRate
                                    pitch:_settings.pitchBase];
        NSString* voice = YWDGatewayVoiceDisplayName(_settings.lanTtsVoice);
        if (self.gatewayPrewarmRunning) {
            self.settingsPreviewStatus.stringValue =
                [NSString stringWithFormat:@"局域网语音包正在预热 %ld/%ld · %@（可继续使用其他页面）",
                                           (long)self.gatewayPrewarmDone, (long)self.gatewayPrewarmTotal,
                                           voice];
            if (self.settingsGatewayStatus) {
                self.settingsGatewayStatus.stringValue = self.settingsPreviewStatus.stringValue;
            }
            return;
        }
        if (total > 0 && have >= total) {
            self.settingsPreviewStatus.stringValue =
                [NSString stringWithFormat:@"局域网语音包已缓存 %ld/%ld · %@ · 听写时可离线播放。",
                                           (long)have, (long)total, voice];
        } else if (have > 0) {
            self.settingsPreviewStatus.stringValue =
                [NSString stringWithFormat:@"局域网语音已缓存 %ld/%ld · %@ · 点击“预热局域网语音包”补齐。",
                                           (long)have, (long)total, voice];
        } else {
            self.settingsPreviewStatus.stringValue =
                [NSString stringWithFormat:@"局域网语音尚未缓存 · 当前 %@ · 未命中时会实时请求网关。",
                                           voice];
        }
        if (self.settingsGatewayStatus) {
            self.settingsGatewayStatus.stringValue = self.settingsPreviewStatus.stringValue;
        }
        return;
    }

    if (self.settingsGatewayStatus) {
        self.settingsGatewayStatus.stringValue =
            @"局域网网关未启用；勾选上方开关后，听写会优先尝试该服务。";
    }
    [self countPrewarmedWords:&have total:&total];
    NSString* profile = YWDVoiceProfileDisplayName(_settings.voiceProfile);
    NSString* disabled = _settings.edgeTtsCacheEnabled ? @"" : @"（当前已关闭预生成语音包）";
    if (total > 0 && have >= total) {
        self.settingsPreviewStatus.stringValue =
            [NSString stringWithFormat:@"语音包已预热 %ld/%ld · %@ · 听写时完全离线。%@",
                                       (long)have, (long)total, profile, disabled];
    } else if (have > 0) {
        self.settingsPreviewStatus.stringValue =
            [NSString stringWithFormat:@"已预热 %ld/%ld · %@ · 点击“预热 EdgeTTS 语音包”补齐剩余词条（需联网）。%@",
                                       (long)have, (long)total, profile, disabled];
    } else {
        self.settingsPreviewStatus.stringValue =
            [NSString stringWithFormat:@"尚未预热 · 当前音色 %@ · 点击“预热 EdgeTTS 语音包”联网下载全部词条。%@",
                                       profile, disabled];
    }
}

- (NSString*)normalizedProxyURL {
    NSString* raw = _settings.ttsProxy ?: @"";
    raw = [raw stringByTrimmingCharactersInSet:
                     [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (raw.length == 0) return @"";
    if ([raw rangeOfString:@"://"].location == NSNotFound) {
        raw = [@"http://" stringByAppendingString:raw];
    }
    NSString* lower = raw.lowercaseString;
    if (![lower hasPrefix:@"http://"] && ![lower hasPrefix:@"https://"]) {
        return nil;
    }
    return raw;
}

- (NSString*)prewarmPythonPath {
    NSFileManager* fm = [NSFileManager defaultManager];
    NSString* override = NSProcessInfo.processInfo.environment[@"YWD_EDGE_PYTHON"];
    if (override.length > 0 && [fm isExecutableFileAtPath:override]) {
        return override;
    }
    NSString* source = [NSString stringWithUTF8String:YWD_SOURCE_DIR];
    NSMutableArray<NSString*>* candidates = [NSMutableArray array];
    for (NSString* venv in @[@".venv-edge", @".venv"]) {
        [candidates addObject:[[source stringByAppendingPathComponent:venv]
            stringByAppendingPathComponent:@"bin/python3"]];
        [candidates addObject:[[source stringByAppendingPathComponent:venv]
            stringByAppendingPathComponent:@"bin/python"]];
    }
    NSString* home = NSHomeDirectory();
    for (NSString* root in @[@"miniconda3", @"anaconda3", @".conda"]) {
        [candidates addObject:[[[home stringByAppendingPathComponent:root]
            stringByAppendingPathComponent:@"envs/YuwenDictation"]
            stringByAppendingPathComponent:@"bin/python"]];
    }
    for (NSString* root in @[@"/opt/homebrew/Caskroom/miniconda/base",
                             @"/usr/local/Caskroom/miniconda/base",
                             @"/opt/miniconda3",
                             @"/opt/anaconda3"]) {
        [candidates addObject:[[root stringByAppendingPathComponent:@"envs/YuwenDictation"]
            stringByAppendingPathComponent:@"bin/python"]];
    }
    [candidates addObjectsFromArray:@[@"/usr/local/bin/python3",
                                      @"/opt/homebrew/bin/python3",
                                      @"/usr/bin/python3"]];
    for (NSString* path in candidates) {
        if ([fm isExecutableFileAtPath:path]) return path;
    }
    return nil;
}

- (void)showInfoAlert:(NSString*)title message:(NSString*)message {
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = title;
    alert.informativeText = message;
    [alert addButtonWithTitle:@"知道了"];
    [alert runModal];
}

- (void)prewarmVoicePack {
    if (self.prewarmRunning) {
        if (self.settingsPreviewStatus) {
            self.settingsPreviewStatus.stringValue = @"语音包正在预热中，请稍候…";
        }
        return;
    }
    [self collectSettingsFromControls];
    [self persistAndApplySettings];

    if (!_settings.edgeTtsCacheEnabled) {
        [self showInfoAlert:@"预生成语音包已关闭"
                    message:@"请先在“数据”卡片勾选“使用预生成 EdgeTTS 语音包”，再预热；否则听写会直接使用本机 Tingting。"];
        return;
    }

    NSString* profileName = YWDVoiceProfileDisplayName(_settings.voiceProfile);
    NSString* voiceName = YWDEdgeVoiceNameForProfile(_settings.voiceProfile);
    NSInteger have = 0;
    NSInteger total = 0;
    [self countPrewarmedWords:&have total:&total];
    if (total > 0 && have >= total) {
        if (self.settingsPreviewStatus) {
            self.settingsPreviewStatus.stringValue =
                [NSString stringWithFormat:@"语音包已全部预热（%ld/%ld），无需重复下载。",
                                           (long)have, (long)total];
        }
        return;
    }

    NSString* proxy = [self normalizedProxyURL];
    if (!proxy) {
        [self showInfoAlert:@"代理格式不支持"
                    message:@"目前只支持 http:// 或 https:// 代理，例如 http://127.0.0.1:9098。\n也可以清空代理，让脚本使用系统或环境变量中的代理设置。"];
        return;
    }

    NSString* proxyText = proxy.length > 0 ? proxy : @"未设置（使用系统/环境代理）";
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = @"预热语音包（需要联网）";
    alert.informativeText = [NSString stringWithFormat:
        @"将为全部 %ld 个词条下载“%@”（%@）语音，已缓存的 %ld 个会自动跳过。\n\n"
        @"· 只有点击此按钮时才会联网；听写过程中仍完全离线。\n"
        @"· 缓存键按当前语速 %ld / 音高 %ld 生成；调整后需重新预热。\n"
        @"· 代理：%@\n\n继续吗？",
        (long)total, profileName, voiceName, (long)have,
        (long)_settings.speechRate, (long)_settings.pitchBase, proxyText];
    [alert addButtonWithTitle:@"开始预热"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;

    NSString* script = [YWDScriptsDirectory() stringByAppendingPathComponent:@"edge_tts_pregen.py"];
    NSFileManager* fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:script]) {
        [self showInfoAlert:@"找不到预热脚本"
                    message:[NSString stringWithFormat:@"缺少 %@。请重新构建应用，或确认 scripts 目录已复制到资源中。", script]];
        return;
    }
    NSString* dataPath = [YWDDataDirectory() stringByAppendingPathComponent:@"小学语文词语表.json"];
    if (![fm fileExistsAtPath:dataPath]) {
        [self showInfoAlert:@"找不到词语表"
                    message:[NSString stringWithFormat:@"缺少 %@，无法确定要预热的词条。", dataPath]];
        return;
    }
    NSString* python = [self prewarmPythonPath];
    if (!python) {
        [self showInfoAlert:@"找不到 Python 环境"
                    message:@"请在项目目录创建 .venv-edge 并安装依赖：\n\npython3 -m venv .venv-edge\n.venv-edge/bin/pip install edge-tts\n\n也可以设置环境变量 YWD_EDGE_PYTHON 指向可用的 Python。ffmpeg 需要安装并在 PATH 中。"];
        return;
    }

    NSTask* task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:python];
    task.arguments = @[
        script,
        @"--data", dataPath,
        @"--cache", YWDEnsureSubdirectory(@"tts"),
        @"--profile", _settings.voiceProfile,
        @"--key-rate", [NSString stringWithFormat:@"%ld", (long)_settings.speechRate],
        @"--key-pitch", [NSString stringWithFormat:@"%ld", (long)_settings.pitchBase],
    ];
    if (proxy.length > 0) {
        task.arguments = [task.arguments arrayByAddingObjectsFromArray:@[@"--proxy", proxy]];
    }

    NSMutableDictionary<NSString*, NSString*>* env =
        [NSProcessInfo.processInfo.environment mutableCopy];
    env[@"PYTHONUNBUFFERED"] = @"1";
    if (proxy.length > 0) {
        env[@"HTTP_PROXY"] = env[@"http_proxy"] = proxy;
        env[@"HTTPS_PROXY"] = env[@"https_proxy"] = proxy;
    }
    NSMutableArray<NSString*>* pathParts =
        [[(env[@"PATH"] ?: @"/usr/bin:/bin:/usr/sbin:/sbin")
            componentsSeparatedByString:@":"] mutableCopy];
    for (NSString* part in @[@"/usr/local/bin", @"/opt/homebrew/bin",
                             @"/usr/bin", @"/bin", @"/usr/sbin", @"/sbin"]) {
        if (![pathParts containsObject:part]) [pathParts addObject:part];
    }
    env[@"PATH"] = [pathParts componentsJoinedByString:@":"];
    task.environment = env;

    NSPipe* pipe = [NSPipe pipe];
    task.standardOutput = pipe;
    task.standardError = pipe;
    NSFileHandle* handle = pipe.fileHandleForReading;
    __weak MainViewController* weakSelf = self;
    handle.readabilityHandler = ^(NSFileHandle* h) {
        NSData* data = h.availableData;
        if (data.length == 0) return;
        NSString* chunk = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        if (chunk.length == 0) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf consumePrewarmChunk:chunk];
        });
    };
    task.terminationHandler = ^(NSTask* finished) {
        handle.readabilityHandler = nil;
        NSData* tail = [handle readDataToEndOfFile];
        NSString* tailText = [[NSString alloc] initWithData:tail encoding:NSUTF8StringEncoding];
        dispatch_async(dispatch_get_main_queue(), ^{
            MainViewController* strongSelf = weakSelf;
            if (!strongSelf) return;
            if (tailText.length > 0) [strongSelf consumePrewarmChunk:tailText];
            [strongSelf finishPrewarmWithExitCode:finished.terminationStatus];
        });
    };

    NSError* launchError = nil;
    if (![task launchAndReturnError:&launchError]) {
        handle.readabilityHandler = nil;
        [self showInfoAlert:@"无法启动预热"
                    message:launchError.localizedDescription ?: @"请检查 Python 路径与权限。"];
        return;
    }
    self.prewarmTask = task;
    self.prewarmRunning = YES;
    self.prewarmBuffer = @"";
    self.prewarmLastError = nil;
    self.prewarmProfile = _settings.voiceProfile;
    self.prewarmKeyRate = _settings.speechRate;
    self.prewarmKeyPitch = _settings.pitchBase;
    if (self.settingsPrewarmButton) self.settingsPrewarmButton.enabled = NO;
    if (self.settingsPreviewStatus) {
        self.settingsPreviewStatus.stringValue =
            [NSString stringWithFormat:@"正在预热语音包 %ld/%ld（已缓存 %ld）…",
                                       (long)have, (long)total, (long)have];
    }
}

- (void)consumePrewarmChunk:(NSString*)chunk {
    if (chunk.length == 0) return;
    self.prewarmBuffer = [(self.prewarmBuffer ?: @"") stringByAppendingString:chunk];
    NSArray<NSString*>* lines = [self.prewarmBuffer componentsSeparatedByString:@"\n"];
    for (NSUInteger i = 0; i + 1 < lines.count; ++i) {
        [self handlePrewarmLine:lines[i]];
    }
    self.prewarmBuffer = lines.lastObject ?: @"";
}

- (void)handlePrewarmLine:(NSString*)rawLine {
    NSString* line = [rawLine stringByTrimmingCharactersInSet:
                                  [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (line.length == 0) return;
    if ([line hasPrefix:@"["]) {
        NSRange slash = [line rangeOfString:@"/"];
        NSRange close = [line rangeOfString:@"]"];
        if (slash.location != NSNotFound && close.location != NSNotFound &&
            slash.location > 1 && close.location > slash.location) {
            NSInteger index = [[line substringWithRange:NSMakeRange(1, slash.location - 1)] integerValue];
            NSInteger total = [[line substringWithRange:
                NSMakeRange(slash.location + 1, close.location - slash.location - 1)] integerValue];
            if (total > 0) {
                if (self.settingsPreviewStatus.window) {
                    self.settingsPreviewStatus.stringValue =
                        [NSString stringWithFormat:@"正在预热语音包 %ld/%ld · %@ · 可继续使用其他页面。",
                                                   (long)index, (long)total,
                                                   YWDVoiceProfileDisplayName(self.prewarmProfile ?: _settings.voiceProfile)];
                }
            }
            return;
        }
    }
    if ([line hasPrefix:@"failed:"] || [line hasPrefix:@"  failed:"]) {
        self.prewarmLastError = line;
        return;
    }
    if ([line containsString:@"ModuleNotFoundError"] ||
        [line containsString:@"No module named"]) {
        self.prewarmLastError = line;
    } else if ([line containsString:@"ffmpeg"]) {
        self.prewarmLastError = line;
    }
}

- (void)finishPrewarmWithExitCode:(int)code {
    BOOL wasRunning = self.prewarmRunning;
    self.prewarmRunning = NO;
    self.prewarmTask = nil;
    self.prewarmBuffer = @"";
    if (self.settingsPrewarmButton) self.settingsPrewarmButton.enabled = YES;
    if (!wasRunning || !self.settingsPreviewStatus.window) {
        self.prewarmLastError = nil;
        self.prewarmProfile = nil;
        return;
    }
    if (code == 0) {
        NSInteger have = 0;
        NSInteger total = 0;
        [self countPrewarmedWords:&have
                            total:&total
                          profile:self.prewarmProfile ?: _settings.voiceProfile
                             rate:self.prewarmKeyRate
                            pitch:self.prewarmKeyPitch];
        self.settingsPreviewStatus.stringValue =
            [NSString stringWithFormat:@"预热完成：已缓存 %ld/%ld 个词条（%@）。听写时完全离线。",
                                       (long)have, (long)total,
                                       YWDVoiceProfileDisplayName(self.prewarmProfile ?: _settings.voiceProfile)];
    } else {
        NSString* detail = self.prewarmLastError ?: @"请检查网络、代理或音频转换工具。";
        if ([detail containsString:@"ModuleNotFoundError"] ||
            [detail containsString:@"No module named"]) {
            detail = @"缺少 edge-tts：请先创建 .venv-edge 并安装依赖（见 docs/07）。";
        } else if ([detail containsString:@"ffmpeg"]) {
            detail = @"未找到 ffmpeg，请安装并确保在 PATH 中。";
        }
        self.settingsPreviewStatus.stringValue =
            [NSString stringWithFormat:@"预热未完成（退出码 %d）：%@", code, detail];
    }
    self.prewarmLastError = nil;
    self.prewarmProfile = nil;
}

#pragma mark - LAN gateway

- (void)previewGatewayVoice {
    [self collectSettingsFromControls];
    [self persistAndApplySettings];
    if (!_settings.voiceEnabled) {
        if (self.settingsGatewayStatus) {
            self.settingsGatewayStatus.stringValue =
                @"语音已关闭：请先在“音频”中勾选“语音”。";
        }
        return;
    }
    NSString* base = _settings.lanTtsBaseURL ?: @"";
    if (base.length == 0) {
        [self showInfoAlert:@"缺少网关地址"
                    message:@"请先在“地址”中填写 tts-gateway 的地址，例如 http://192.168.50.249:8080。"];
        return;
    }

    NSString* voice = YWDNormalizedGatewayVoice(_settings.lanTtsVoice);
    if (self.settingsGatewayStatus) {
        self.settingsGatewayStatus.stringValue = [NSString stringWithFormat:
            @"正在生成试听「奇观」· %@ …", YWDGatewayVoiceDisplayName(voice)];
    }

    // Dedicated service so the preview works even when the gateway is not the
    // enabled dictation source. Playback still goes through self.tts so the
    // user's volume/mute settings apply.
    TtsService* preview = [[TtsService alloc] initWithDirectory:YWDEnsureSubdirectory(@"tts")];
    preview.gatewayEnabled = YES;
    preview.gatewayBaseURL = base;
    preview.gatewayVoice = voice;
    preview.speechRate = _settings.speechRate;
    preview.pitchBase = _settings.pitchBase;

    __weak MainViewController* weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError* error = nil;
        BOOL ok = [preview fetchGatewayWord:@"奇观" force:NO error:&error];
        NSString* path = ok ? [preview gatewayCachedPathForWord:@"奇观"] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            MainViewController* s = weakSelf;
            if (!s) return;
            if (!ok || path.length == 0) {
                if (s.settingsGatewayStatus) {
                    s.settingsGatewayStatus.stringValue = [NSString stringWithFormat:
                        @"试听失败：%@",
                        error.localizedDescription ?: @"局域网语音服务不可用"];
                }
                return;
            }
            [s.tts stop];
            [s.tts playFile:path error:nil];
            if (s.settingsGatewayStatus) {
                s.settingsGatewayStatus.stringValue = [NSString stringWithFormat:
                    @"正在试听「奇观」· 本地语音服务 · %@ · 语速 %ld（音高不生效）",
                    YWDGatewayVoiceDisplayName(voice), (long)s->_settings.speechRate];
            }
        });
    });
}

- (void)probeGateway {
    [self collectSettingsFromControls];
    [self persistAndApplySettings];
    if (self.settingsGatewayStatus) {
        self.settingsGatewayStatus.stringValue = @"正在检测局域网语音服务…";
    }
    TtsService* probe = [[TtsService alloc] initWithDirectory:YWDEnsureSubdirectory(@"tts")];
    probe.gatewayBaseURL = _settings.lanTtsBaseURL;
    __weak MainViewController* weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSString* summary = nil;
        NSError* error = nil;
        BOOL ok = [probe probeGatewayWithSummary:&summary error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            MainViewController* s = weakSelf;
            if (!s || !s.settingsGatewayStatus) return;
            s.settingsGatewayStatus.stringValue = ok
                ? [NSString stringWithFormat:@"检测成功：%@", summary ?: @"服务可用"]
                : [NSString stringWithFormat:@"检测失败：%@",
                                             error.localizedDescription ?: @"未知错误"];
        });
    });
}

- (void)prewarmGatewayVoicePack {
    if (self.gatewayPrewarmRunning) {
        if (self.settingsGatewayStatus) {
            self.settingsGatewayStatus.stringValue = @"局域网语音包正在预热，请稍候…";
        }
        return;
    }
    [self collectSettingsFromControls];
    [self persistAndApplySettings];

    if (!_settings.lanTtsEnabled) {
        [self showInfoAlert:@"局域网语音未启用"
                    message:@"请先勾选“启用局域网 TTS 网关”，再预热。未启用时听写不会访问该服务。"];
        return;
    }
    NSString* base = _settings.lanTtsBaseURL ?: @"";
    if (base.length == 0) {
        [self showInfoAlert:@"缺少网关地址"
                    message:@"请在“地址”中填写 tts-gateway 的地址，例如 http://192.168.50.249:8080。"];
        return;
    }

    NSString* voice = YWDNormalizedGatewayVoice(_settings.lanTtsVoice);
    NSInteger have = 0;
    NSInteger total = 0;
    [self countGatewayPrewarmedWords:&have
                               total:&total
                                voice:voice
                                 rate:_settings.speechRate
                                pitch:_settings.pitchBase];
    if (total > 0 && have >= total) {
        if (self.settingsGatewayStatus) {
            self.settingsGatewayStatus.stringValue =
                [NSString stringWithFormat:@"局域网语音包已全部缓存（%ld/%ld），无需重复下载。",
                                           (long)have, (long)total];
        }
        return;
    }

    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = @"预热局域网语音包";
    alert.informativeText = [NSString stringWithFormat:
        @"将通过局域网网关为 %ld 个词条生成“%@”（%@）语音，已缓存的 %ld 个会自动跳过。\n\n"
        @"· 只在与局域网网关之间传输，不经过外网。\n"
        @"· 缓存键按当前语速 %ld / 音高 %ld 生成；网关不支持音高。\n"
        @"· 网关地址：%@\n\n继续吗？",
        (long)total, YWDGatewayVoiceDisplayName(voice), voice, (long)have,
        (long)_settings.speechRate, (long)_settings.pitchBase, base];
    [alert addButtonWithTitle:@"开始预热"];
    [alert addButtonWithTitle:@"取消"];
    if ([alert runModal] != NSAlertFirstButtonReturn) return;

    NSMutableArray<NSString*>* words = [NSMutableArray array];
    NSMutableSet<NSString*>* seen = [NSMutableSet set];
    for (const auto& unit : _book.units) {
        for (const auto& section : unit.sections) {
            for (const auto& word : section.words) {
                NSString* text = [NSString stringWithUTF8String:word.c_str()];
                if (text.length == 0 || [seen containsObject:text]) continue;
                [seen addObject:text];
                [words addObject:text];
            }
        }
    }
    if (words.count == 0) {
        [self showInfoAlert:@"没有可预热的词条" message:@"词语表为空，无法预热。"];
        return;
    }

    TtsService* gateway = [[TtsService alloc] initWithDirectory:YWDEnsureSubdirectory(@"tts")];
    gateway.gatewayEnabled = YES;
    gateway.gatewayBaseURL = base;
    gateway.gatewayVoice = voice;
    gateway.speechRate = _settings.speechRate;
    gateway.pitchBase = _settings.pitchBase;

    self.gatewayPrewarmRunning = YES;
    self.gatewayPrewarmDone = 0;
    self.gatewayPrewarmTotal = (NSInteger)words.count;
    self.gatewayPrewarmFailed = 0;
    if (self.settingsGatewayPrewarmButton) self.settingsGatewayPrewarmButton.enabled = NO;
    if (self.settingsGatewayStatus) {
        self.settingsGatewayStatus.stringValue =
            [NSString stringWithFormat:@"局域网语音包正在预热 0/%ld …（可继续使用其他页面）",
                                       (long)words.count];
    }

    __weak MainViewController* weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSInteger done = 0;
        NSInteger failed = 0;
        for (NSUInteger i = 0; i < words.count; ++i) {
            NSError* error = nil;
            if ([gateway fetchGatewayWord:words[i] force:NO error:&error]) {
                ++done;
            } else {
                ++failed;
            }
            NSInteger completed = (NSInteger)i + 1;
            dispatch_async(dispatch_get_main_queue(), ^{
                MainViewController* s = weakSelf;
                if (!s) return;
                s.gatewayPrewarmDone = completed;
                s.gatewayPrewarmFailed = failed;
                if (s.gatewayPrewarmRunning && s.settingsGatewayStatus) {
                    s.settingsGatewayStatus.stringValue = [NSString stringWithFormat:
                        @"局域网语音包预热 %ld/%ld（失败 %ld）…（可继续使用其他页面）",
                        (long)completed, (long)words.count, (long)failed];
                }
            });
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            MainViewController* s = weakSelf;
            if (!s) return;
            s.gatewayPrewarmRunning = NO;
            s.gatewayPrewarmDone = done;
            s.gatewayPrewarmFailed = failed;
            [s refreshPrewarmStatus];
            if (s.settingsGatewayStatus) {
                if (failed > 0) {
                    s.settingsGatewayStatus.stringValue = [NSString stringWithFormat:
                        @"局域网预热结束：新增 %ld，失败 %ld。请用“检测服务”确认网关在线或更新地址。",
                        (long)done, (long)failed];
                } else {
                    s.settingsGatewayStatus.stringValue = [NSString stringWithFormat:
                        @"局域网预热完成：新增 %ld 个词条。", (long)done];
                }
            }
        });
    });
}

- (BOOL)confirmDestructiveAction:(NSString*)title message:(NSString*)message {
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = title;
    alert.informativeText = message;
    [alert addButtonWithTitle:@"确定"];
    [alert addButtonWithTitle:@"取消"];
    return [alert runModal] == NSAlertFirstButtonReturn;
}

- (void)openDataFolder {
    [[NSWorkspace sharedWorkspace] openURL:[NSURL fileURLWithPath:YWDAppSupportDirectory()]];
    if (self.settingsDataStatus) {
        self.settingsDataStatus.stringValue = @"已在 Finder 打开数据目录";
    }
}

- (void)cleanPhotos {
    if (![self confirmDestructiveAction:@"清理照片"
                                message:@"将删除本机保存的全部听写照片，无法恢复。设置、成绩与语音缓存不受影响。"]) {
        return;
    }
    NSString* dir = YWDEnsureSubdirectory(@"photos");
    NSFileManager* fm = [NSFileManager defaultManager];
    NSArray<NSString*>* files = [fm contentsOfDirectoryAtPath:dir error:nil];
    NSInteger removed = 0;
    for (NSString* name in files) {
        if ([fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:nil]) {
            ++removed;
        }
    }
    if (self.settingsDataStatus) {
        self.settingsDataStatus.stringValue =
            [NSString stringWithFormat:@"已清理 %ld 张照片", (long)removed];
    }
}

- (void)cleanTtsCache {
    if (![self confirmDestructiveAction:@"清理语音缓存"
                                message:@"将删除已生成的 WAV 语音，下次听写会重新生成。若使用 EdgeTTS 或局域网网关预生成缓存，清理后需重新预热才能离线使用。"]) {
        return;
    }
    NSString* dir = YWDEnsureSubdirectory(@"tts");
    NSFileManager* fm = [NSFileManager defaultManager];
    NSArray<NSString*>* files = [fm contentsOfDirectoryAtPath:dir error:nil];
    NSInteger removed = 0;
    for (NSString* name in files) {
        if ([fm removeItemAtPath:[dir stringByAppendingPathComponent:name] error:nil]) {
            ++removed;
        }
    }
    [self.tts stop];
    if (self.settingsDataStatus) {
        self.settingsDataStatus.stringValue =
            [NSString stringWithFormat:@"已清理 %ld 个语音文件", (long)removed];
    }
}

- (void)resetSettings {
    if (![self confirmDestructiveAction:@"恢复默认设置"
                                message:@"将恢复语速、音量、声音开关与专注模式默认值；不会删除成绩、错词或照片。"]) {
        return;
    }
    _settings = [[AppSettings alloc] init];
    [self persistAndApplySettings];
    if (self.settingsDataStatus) {
        self.settingsDataStatus.stringValue = @"已恢复默认设置";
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
    if (_thirdPlayTimer) {
        [_thirdPlayTimer invalidate];
        _thirdPlayTimer = nil;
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
                                                        S(section.displayLabel()),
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
    _currentLevelLabel = section.displayLabel();
    _currentLevelId = std::to_string(unit.unit) + "-" + std::to_string(ref.sectionIndex);
    _currentWords.clear();
    _currentMetas.clear();
    for (std::size_t idx : section.practiceOrder()) {
        _currentWords.push_back(section.words[idx]);
        if (idx < section.metas.size()) {
            _currentMetas.push_back(section.metas[idx]);
        } else {
            WordMeta fallback;
            fallback.word = section.words[idx];
            _currentMetas.push_back(fallback);
        }
    }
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

    NSTextField* sub = [self labelWithText:[NSString stringWithFormat:@"%@ · %lu 个词语 · 每个词读 %ld 遍",
                                                                     S(_currentUnitName),
                                                                     (unsigned long)_currentWords.size(),
                                                                     (long)_settings.repeats]
                                     frame:NSMakeRect(24, 610, 900, 22)
                                      font:[NSFont systemFontOfSize:14]
                                     color:YWDDim()];
    [page addSubview:sub];

    std::string code = buildBriefingCode(_currentWords);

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
    NSButton* back = [self buttonWithTitle:@"返回词汇表"
                                     frame:NSMakeRect(396, 100, 130, 38)
                                    action:@selector(showMapAction)];
    [page addSubview:back];

    [self setPage:page];
    [self.audio playBGM];
    [self showMascotMessage:[NSString stringWithFormat:
        @"准备好了就点“运行（开始听写）”，每个词会读 %ld 遍。", (long)_settings.repeats]];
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

    NSTextField* hint = [self labelWithText:[NSString stringWithFormat:
        @"请准备好纸和笔 · 看屏幕中间的拼音写词语 · 每个词读 %ld 遍", (long)_settings.repeats]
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
        const NSUInteger total = words.size();
        NSUInteger index = 0;
        for (const auto& word : words) {
            [tts prepareWord:S(word) error:nil];
            ++index;
            const NSUInteger shown = index;
            dispatch_async(dispatch_get_main_queue(), ^{
                MainViewController* s = weakSelf;
                if (!s || s->_dictationPage != s.currentPage) return;
                s.dictationStatusLabel.stringValue =
                    [NSString stringWithFormat:@"正在准备语音 %lu/%lu…",
                                               (unsigned long)shown, (unsigned long)total];
            });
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
        const NSInteger waitSeconds = MAX(3, MIN(15, (NSInteger)lround(_settings.waitSeconds)));
        self.dictationStatusLabel.stringValue =
            [NSString stringWithFormat:@"语音不可用，%ld 秒后自动下一个", (long)waitSeconds];
        __weak MainViewController* weakSelf = self;
        _advanceTimer = [NSTimer scheduledTimerWithTimeInterval:(NSTimeInterval)waitSeconds
                                                        repeats:NO
                                                          block:^(NSTimer* timer) {
            MainViewController* s = weakSelf;
            if (s && !s.paused) [s advanceWord];
        }];
        return;
    }

    NSTimeInterval duration = [self.tts playFile:path error:&error];
    if (duration < 0.05) duration = 0.8;
    const NSInteger repeats = MAX(1, MIN(3, _settings.repeats));
    const NSTimeInterval waitSeconds = MAX(3.0, MIN(15.0, _settings.waitSeconds));
    const NSTimeInterval gap = 1.5;
    __weak MainViewController* weakSelf = self;

    if (repeats >= 2) {
        _secondPlayTimer = [NSTimer scheduledTimerWithTimeInterval:duration + gap
                                                           repeats:NO
                                                             block:^(NSTimer* timer) {
            MainViewController* s = weakSelf;
            if (s && !s.paused) {
                [s.tts playFile:path error:nil];
            }
        }];
    }
    if (repeats >= 3) {
        _thirdPlayTimer = [NSTimer scheduledTimerWithTimeInterval:2.0 * (duration + gap)
                                                          repeats:NO
                                                            block:^(NSTimer* timer) {
            MainViewController* s = weakSelf;
            if (s && !s.paused) {
                [s.tts playFile:path error:nil];
            }
        }];
    }

    const NSTimeInterval advanceDelay = repeats * duration + (repeats - 1) * gap + waitSeconds;
    _advanceTimer = [NSTimer scheduledTimerWithTimeInterval:advanceDelay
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

    NSTextField* hint = [self labelWithText:@"请把听写纸放平，手机竖直、正上方拍摄；让纸张四角都入镜，避免透视变形。"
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
    NSButton* rotatePhoto = [self buttonWithTitle:@"旋转照片"
                                            frame:NSMakeRect(758, 582, 100, 34)
                                           action:@selector(rotatePhoto)];
    [page addSubview:rotatePhoto];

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
    NSButton* back = [self buttonWithTitle:@"返回词汇表"
                                     frame:NSMakeRect(962, 96, 120, 40)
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
        NSInteger turns = 0;
        NSString* orientationNote = nil;
        if (ok) {
            NSError* normalizeError = nil;
            if ([PhotoService normalizeOrientationAtPath:path
                                            appliedTurns:&turns
                                                   error:&normalizeError]) {
                if (turns % 4 != 0) {
                    orientationNote = [NSString stringWithFormat:
                        @"已自动纠正照片方向（旋转 %ld°）", (long)(turns * 90)];
                }
            } else {
                NSLog(@"photo orientation normalize failed: %@",
                      normalizeError.localizedDescription);
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            MainViewController* s = weakSelf;
            if (!s) return;
            if (ok) {
                [s loadPhotoAtPath:path];
                if (orientationNote.length > 0) {
                    s.photoStatusLabel.stringValue =
                        [NSString stringWithFormat:@"照片已加载 · %@ · 点击“开始分析”",
                                                   orientationNote];
                }
            } else {
                [s alert:@"拍照失败" message:error.localizedDescription ?: @"请检查摄像头权限或改用导入图片"];
            }
        });
    });
}

- (void)rotatePhoto {
    if (_currentImagePath.length == 0) {
        [self alert:@"还没有图片" message:@"请先拍照或导入图片，再旋转。"];
        return;
    }
    NSString* photosDir = YWDEnsureSubdirectory(@"photos");
    NSString* prefix = [photosDir stringByAppendingString:@"/"];
    NSString* path = _currentImagePath;
    NSFileManager* fm = [NSFileManager defaultManager];

    // Never modify an imported original; work on a copy in the app folder.
    if (![path hasPrefix:prefix]) {
        NSString* copy = [photosDir stringByAppendingPathComponent:
            [NSString stringWithFormat:@"capture-rotate-%@.jpg", NSUUID.UUID.UUIDString]];
        NSError* copyError = nil;
        if (![fm copyItemAtPath:path toPath:copy error:&copyError]) {
            [self alert:@"无法旋转照片"
                message:copyError.localizedDescription ?: @"请检查图片是否可读"];
            return;
        }
        path = copy;
        _currentImagePath = copy;
    }

    self.photoStatusLabel.stringValue = @"正在旋转照片…";
    self.analyzeButton.enabled = NO;
    __weak MainViewController* weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError* error = nil;
        BOOL ok = [PhotoService rotateImageAtPath:path clockwiseTurns:1 error:&error];
        dispatch_async(dispatch_get_main_queue(), ^{
            MainViewController* s = weakSelf;
            if (!s) return;
            if (ok) {
                [s loadPhotoAtPath:path];
                s.photoStatusLabel.stringValue = @"照片已旋转 90°；可继续旋转或点击“开始分析”";
            } else {
                [s alert:@"旋转失败" message:error.localizedDescription ?: @"请重试"];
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
    NSButton* map = [self buttonWithTitle:@"回词汇表"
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
    const WordBook& book = _book;
    std::stable_sort(errors.begin(), errors.end(), [&book](const auto& a, const auto& b) {
        return reviewBefore(book, a.first, a.second, b.first, b.second);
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
    NSButton* back = [self buttonWithTitle:@"回词汇表"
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
    const WordBook& book = _book;
    std::stable_sort(errors.begin(), errors.end(), [&book](const auto& a, const auto& b) {
        return reviewBefore(book, a.first, a.second, b.first, b.second);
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
    [self showSettings];
    [self showMap];
    NSLog(@"UI smoke pages: map/briefing/photo/manual/errors/settings/map built");
}

- (void)alert:(NSString*)title message:(NSString*)message {
    NSAlert* alert = [[NSAlert alloc] init];
    alert.messageText = title ?: @"提示";
    alert.informativeText = message ?: @"";
    [alert runModal];
}

@end
