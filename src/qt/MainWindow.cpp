#include "MainWindow.h"

#include <QCheckBox>
#include <QDebug>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileDialog>
#include <QFileInfo>
#include <QFrame>
#include <QFutureWatcher>
#include <QHBoxLayout>
#include <QIcon>
#include <QImageReader>
#include <QLabel>
#include <QMessageBox>
#include <QPair>
#include <QPointer>
#include <QPushButton>
#include <QRandomGenerator>
#include <QSignalBlocker>
#include <QStringList>
#include <QTimer>
#include <QToolButton>
#include <QUrl>
#include <QVBoxLayout>
#include <QtConcurrent/QtConcurrentRun>

#include <algorithm>
#include <cmath>

#include "AudioService.h"
#include "BookRepository.h"
#include "BriefingCode.h"
#include "DateUtil.h"
#include "Leitner.h"
#include "MatchEngine.h"
#include "Pages.h"
#include "Paths.h"
#include "SpeechService.h"
#include "Widgets.h"

namespace ywd::qt {
namespace {

QString pathQ(const std::filesystem::path& path) {
    const auto utf8 = path.u8string();
    return QString::fromUtf8(reinterpret_cast<const char*>(utf8.data()),
                             static_cast<int>(utf8.size()));
}

int clampInt(int value, int minimum, int maximum) {
    return std::clamp(value, minimum, maximum);
}

}  // namespace

MainWindow::MainWindow(QtAppPaths paths, bool smokeMode, QWidget* parent)
    : QMainWindow(parent),
      paths_(std::move(paths)),
      smokeMode_(smokeMode),
      progress_(paths_.supportDir / "progress.json"),
      settingsStore_(paths_.supportDir / "settings.json") {
    setWindowTitle(QStringLiteral("汉字探险 · 四年级上册"));
    // Fits a 1366x768 laptop after the title bar; maximising still works.
    resize(1100, 720);
    setMinimumSize(920, 620);

    ywd::platform::ensureDirectory(paths_.supportDir);
    ywd::platform::ensureDirectory(paths_.supportDir / "tts");
    tts_ = new SpeechService(pathQ(paths_.supportDir / "tts"), this);
    audio_ = new AudioService(pathQ(paths_.assetsDir), this);

    buildShell();

    secondPlayTimer_ = new QTimer(this);
    secondPlayTimer_->setSingleShot(true);
    connect(secondPlayTimer_, &QTimer::timeout, this, [this] {
        if (paused_ || pageKind_ != PageKind::Dictation || dictationClip_.isEmpty()) {
            return;
        }
        tts_->playFile(dictationClip_);
    });

    thirdPlayTimer_ = new QTimer(this);
    thirdPlayTimer_->setSingleShot(true);
    connect(thirdPlayTimer_, &QTimer::timeout, this, [this] {
        if (paused_ || pageKind_ != PageKind::Dictation || dictationClip_.isEmpty()) {
            return;
        }
        tts_->playFile(dictationClip_);
    });

    advanceTimer_ = new QTimer(this);
    advanceTimer_->setSingleShot(true);
    connect(advanceTimer_, &QTimer::timeout, this, [this] {
        if (paused_ || pageKind_ != PageKind::Dictation) return;
        advanceWord();
    });
}

MainWindow::~MainWindow() = default;

bool MainWindow::initialize(QString* error) {
    std::string loadError;
    if (!ywd::platform::loadWordBook(paths_.dataDir, book_, &loadError)) {
        const QString message = toQ(loadError);
        showDataError(message);
        if (error) *error = message;
        return false;
    }
    lessonRefs_.clear();
    for (std::size_t u = 0; u < book_.units.size(); ++u) {
        for (std::size_t s = 0; s < book_.units[u].sections.size(); ++s) {
            lessonRefs_.push_back(
                {static_cast<int>(u), static_cast<int>(s)});
        }
    }

    profile_ = progress_.load();
    settings_ = settingsStore_.load();
    pinyin_.clear();
    ywd::platform::loadPinyinTable(paths_.dataDir / "pinyin.json", pinyin_, nullptr);

    applySettings();
    showMap();
    return true;
}

void MainWindow::buildShell() {
    auto* root = new QWidget;
    root->setObjectName(QStringLiteral("Root"));
    setCentralWidget(root);
    auto* rootLayout = new QVBoxLayout(root);
    rootLayout->setContentsMargins(0, 0, 0, 0);
    rootLayout->setSpacing(0);

    auto* header = new QFrame;
    header->setObjectName(QStringLiteral("Header"));
    header->setFixedHeight(64);
    auto* headerLayout = new QHBoxLayout(header);
    headerLayout->setContentsMargins(12, 8, 12, 8);
    headerLayout->setSpacing(8);

    mascot_ = new QToolButton;
    mascot_->setAutoRaise(true);
    mascot_->setIcon(QIcon(pathQ(paths_.imagesDir / "logo.png")));
    mascot_->setIconSize(QSize(44, 44));
    mascot_->setFixedSize(50, 50);
    mascot_->setCursor(Qt::PointingHandCursor);
    mascot_->setToolTip(QStringLiteral("点我和小葵打个招呼"));
    connect(mascot_, &QToolButton::clicked, this, [this] {
        static const QStringList lines = {
            QStringLiteral("小葵在基地等你，写对一个词就充一格能量！"),
            QStringLiteral("听不清就按“重播”，把拼音看清楚再写。"),
            QStringLiteral("写完先自己检查一遍，再拍照，会更稳。"),
            QStringLiteral("慢慢写，写对比写快更重要。"),
            QStringLiteral("今天的努力，会变成明天的星星。"),
        };
        showMascotMessage(
            lines[QRandomGenerator::global()->bounded(static_cast<int>(lines.size()))]);
    });
    headerLayout->addWidget(mascot_);

    headerLayout->addWidget(
        makeLabel(QStringLiteral("汉字探险 · 四年级上册"), "AppTitle"));

    statsLabel_ = makeLabel(QString(), "Stats");
    statsLabel_->setMinimumWidth(260);
    headerLayout->addWidget(statsLabel_);
    headerLayout->addStretch(1);

    auto* mapButton = makeButton(QStringLiteral("词汇表"));
    connect(mapButton, &QPushButton::clicked, this, &MainWindow::showMap);
    headerLayout->addWidget(mapButton);

    auto* errorsButton = makeButton(QStringLiteral("错词本"));
    connect(errorsButton, &QPushButton::clicked, this, &MainWindow::showErrors);
    headerLayout->addWidget(errorsButton);

    soundCheckbox_ = new QCheckBox(QStringLiteral("声音"));
    soundCheckbox_->setToolTip(QStringLiteral("语音朗读与音效"));
    connect(soundCheckbox_, &QCheckBox::toggled, this, [this](bool on) {
        settings_.voiceEnabled = on;
        settings_.sfxEnabled = on;
        persistAndApplySettings();
    });
    headerLayout->addWidget(soundCheckbox_);

    musicCheckbox_ = new QCheckBox(QStringLiteral("音乐"));
    connect(musicCheckbox_, &QCheckBox::toggled, this, [this](bool on) {
        settings_.musicEnabled = on;
        persistAndApplySettings();
    });
    headerLayout->addWidget(musicCheckbox_);

    auto* settingsButton = makeButton(QStringLiteral("设置"));
    connect(settingsButton, &QPushButton::clicked, this, &MainWindow::showSettings);
    headerLayout->addWidget(settingsButton);

    rootLayout->addWidget(header);

    pageHost_ = new QWidget;
    pageHost_->setObjectName(QStringLiteral("PageArea"));
    pageHostLayout_ = new QVBoxLayout(pageHost_);
    pageHostLayout_->setContentsMargins(0, 0, 0, 0);
    pageHostLayout_->setSpacing(0);
    rootLayout->addWidget(pageHost_, 1);

    auto* bubbleRow = new QHBoxLayout;
    bubbleRow->setContentsMargins(0, 0, 0, 8);
    bubbleRow->addStretch(1);
    bubble_ = makeLabel(QString(), "MascotBubble", Qt::AlignCenter);
    bubble_->setMinimumWidth(480);
    bubble_->setMaximumWidth(760);
    bubble_->hide();
    bubbleRow->addWidget(bubble_);
    bubbleRow->addStretch(1);
    rootLayout->addLayout(bubbleRow);

    bubbleTimer_ = new QTimer(this);
    bubbleTimer_->setSingleShot(true);
    connect(bubbleTimer_, &QTimer::timeout, this, [this] { bubble_->hide(); });
}

void MainWindow::setPage(QWidget* page, PageKind kind) {
    if (currentPage_) {
        pageHostLayout_->removeWidget(currentPage_);
        currentPage_->deleteLater();
    }
    currentPage_ = page;
    pageKind_ = kind;
    if (page) pageHostLayout_->addWidget(page);
}

void MainWindow::updateStats() {
    statsLabel_->setText(QStringLiteral("★ %1   XP %2   能量币 %3")
                             .arg(profile_.totalStars())
                             .arg(profile_.xp)
                             .arg(profile_.coins));
}

void MainWindow::showMascotMessage(const QString& message) {
    if (message.isEmpty() || settings_.focusMode || !bubble_) return;
    bubble_->setText(message);
    bubble_->show();
    bubbleTimer_->start(4000);
}

void MainWindow::showDataError(const QString& message) {
    auto* page = new QWidget;
    page->setObjectName(QStringLiteral("PageArea"));
    auto* layout = new QVBoxLayout(page);
    layout->setContentsMargins(40, 40, 40, 40);
    layout->setSpacing(12);
    layout->addWidget(makeLabel(QStringLiteral("数据加载失败"), "PageTitle"));
    auto* detail = makeLabel(message, "Error");
    detail->setWordWrap(true);
    layout->addWidget(detail);
    layout->addStretch(1);
    setPage(page, PageKind::None);
}

void MainWindow::updateTtsConfig() {
    SpeechConfig config;
    config.muted = !settings_.voiceEnabled;
    config.rate = settings_.speechRate;
    config.pitch = settings_.pitchBase;
    config.volume = settings_.voiceVolume;
    config.edgeCacheEnabled = settings_.edgeTtsCacheEnabled;
    config.voiceProfile = toQ(settings_.voiceProfile);
    config.gatewayEnabled = settings_.lanTtsEnabled;
    config.gatewayBaseUrl = toQ(settings_.lanTtsBaseURL);
    config.gatewayVoice = toQ(settings_.lanTtsVoice);
    config.cacheDir = pathQ(paths_.supportDir / "tts");
    tts_->setConfig(config);
}

void MainWindow::applySettings() {
    settings_.clampToValidRange();
    updateTtsConfig();
    audio_->applySettings(settings_.musicEnabled && !settings_.focusMode,
                          settings_.sfxEnabled && !settings_.focusMode,
                          settings_.bgmVolume, settings_.sfxVolume);
    if (settings_.musicEnabled && !settings_.focusMode &&
        pageKind_ != PageKind::Dictation && pageKind_ != PageKind::Photo) {
        audio_->playBgm();
    }
    mascot_->setVisible(!settings_.focusMode);
    if (settings_.focusMode) {
        bubble_->hide();
        bubbleTimer_->stop();
    }
    if (soundCheckbox_) {
        QSignalBlocker blocker(soundCheckbox_);
        soundCheckbox_->setChecked(settings_.voiceEnabled);
    }
    if (musicCheckbox_) {
        QSignalBlocker blocker(musicCheckbox_);
        musicCheckbox_->setChecked(settings_.musicEnabled);
    }
    updateStats();
}

void MainWindow::persistAndApplySettings() {
    settings_.clampToValidRange();
    std::string error;
    if (!settingsStore_.save(settings_, &error)) {
        qWarning("save settings failed: %s", error.c_str());
    }
    applySettings();
}

void MainWindow::cancelDictationTimers() {
    if (secondPlayTimer_) secondPlayTimer_->stop();
    if (thirdPlayTimer_) thirdPlayTimer_->stop();
    if (advanceTimer_) advanceTimer_->stop();
}

void MainWindow::stopDictation() {
    cancelDictationTimers();
    if (tts_) tts_->stop();
    dictationClip_.clear();
    paused_ = false;
}

// ------------------------------------------------------------------ Map

void MainWindow::showMap() {
    stopDictation();
    auto* page = new MapPage(book_, profile_);
    connect(page, &MapPage::lessonSelected, this,
            [this](int index) { startLevel(index); });
    setPage(page, PageKind::Map);
    audio_->playBgm();
    showMascotMessage(
        profile_.totalStars() == 0
            ? QStringLiteral("先选第 1 课，方块基地等你充能！")
            : QStringLiteral("今天想挑战哪一关？写完记得拍照评分。"));
}

void MainWindow::startLevel(int flatIndex) {
    if (flatIndex < 0 || flatIndex >= static_cast<int>(lessonRefs_.size())) return;
    const LessonRef ref = lessonRefs_[static_cast<std::size_t>(flatIndex)];
    const Unit& unit = book_.units[static_cast<std::size_t>(ref.unitIndex)];
    const Section& section =
        unit.sections[static_cast<std::size_t>(ref.sectionIndex)];
    currentUnitName_ = unit.name;
    currentLevelLabel_ = section.displayLabel();
    currentLevelId_ =
        std::to_string(unit.unit) + "-" + std::to_string(ref.sectionIndex);
    currentWords_.clear();
    currentMetas_.clear();
    for (std::size_t idx : section.practiceOrder()) {
        currentWords_.push_back(section.words[idx]);
        if (idx < section.metas.size()) {
            currentMetas_.push_back(section.metas[idx]);
        } else {
            WordMeta fallback;
            fallback.word = section.words[idx];
            currentMetas_.push_back(std::move(fallback));
        }
    }
    isReview_ = false;
    showBriefing();
}

void MainWindow::showBriefing() {
    stopDictation();
    const std::string code = buildBriefingCode(currentWords_);
    auto* page = new BriefingPage(
        toQ(currentLevelLabel_), toQ(currentUnitName_),
        static_cast<int>(currentWords_.size()), settings_.repeats, toQ(code));
    connect(page, &BriefingPage::runRequested, this, &MainWindow::showDictation);
    connect(page, &BriefingPage::backRequested, this, &MainWindow::showMap);
    setPage(page, PageKind::Briefing);
    audio_->playBgm();
    showMascotMessage(
        QStringLiteral("准备好了就点“运行（开始听写）”，每个词会读 %1 遍。")
            .arg(settings_.repeats));
}

// ------------------------------------------------------------- Dictation

void MainWindow::showDictation() {
    stopDictation();
    audio_->stopBgm();
    if (currentWords_.empty()) {
        showMap();
        return;
    }
    dictationIndex_ = 0;
    paused_ = false;

    auto* page = new DictationPage(static_cast<int>(currentWords_.size()),
                                   settings_.repeats);
    page->setControlsEnabled(false);
    connect(page, &DictationPage::replayRequested, this,
            &MainWindow::playCurrentWord);
    connect(page, &DictationPage::pauseRequested, this,
            &MainWindow::togglePause);
    connect(page, &DictationPage::skipRequested, this,
            &MainWindow::advanceWord);
    connect(page, &DictationPage::finishRequested, this,
            &MainWindow::finishDictation);
    setPage(page, PageKind::Dictation);
    showMascotMessage(QStringLiteral("拼音会显示在屏幕中间，听不清就按“重播”。"));
    prepareClips();
}

void MainWindow::prepareClips() {
    auto* page = qobject_cast<DictationPage*>(currentPage_);
    if (!page) return;
    const QPointer<DictationPage> guard(page);
    const std::vector<std::string> words = currentWords_;
    const int total = static_cast<int>(words.size());

    auto* watcher = new QFutureWatcher<void>(this);
    connect(watcher, &QFutureWatcher<void>::finished, this, [this, watcher, guard] {
        watcher->deleteLater();
        if (!guard || currentPage_ != guard.data()) return;
        guard->setControlsEnabled(true);
        startDictation();
    });
    watcher->setFuture(QtConcurrent::run([this, words, guard, total] {
        for (int i = 0; i < total; ++i) {
            QString error;
            const QString path = tts_->prepareWord(toQ(words[static_cast<std::size_t>(i)]),
                                                   &error);
            const bool ok = !path.isEmpty();
            QMetaObject::invokeMethod(
                this,
                [guard, i, total, ok, error] {
                    if (!guard) return;
                    if (ok) {
                        guard->setStatus(
                            QStringLiteral("正在准备语音 %1/%2…").arg(i + 1).arg(total));
                    } else {
                        guard->setStatus(QStringLiteral("第 %1 个词语音不可用：%2")
                                             .arg(i + 1)
                                             .arg(error));
                    }
                },
                Qt::QueuedConnection);
        }
    }));
}

void MainWindow::startDictation() {
    if (pageKind_ != PageKind::Dictation) return;
    dictationIndex_ = 0;
    paused_ = false;
    if (auto* page = qobject_cast<DictationPage*>(currentPage_)) {
        page->setPaused(false);
    }
    playCurrentWord();
}

void MainWindow::playCurrentWord() {
    cancelDictationTimers();
    tts_->stop();
    if (pageKind_ != PageKind::Dictation) return;
    auto* page = qobject_cast<DictationPage*>(currentPage_);
    if (!page) return;
    if (dictationIndex_ >= static_cast<int>(currentWords_.size())) {
        finishDictation();
        return;
    }

    const std::string& word = currentWords_[static_cast<std::size_t>(dictationIndex_)];
    const auto pinyinIt = pinyin_.find(word);
    page->setPinyin(pinyinIt == pinyin_.end() ? QStringLiteral("…")
                                              : toQ(pinyinIt->second));
    page->setProgress(dictationIndex_ + 1, static_cast<int>(currentWords_.size()));
    page->setStatus(
        QStringLiteral("正在读第 %1 个词…").arg(dictationIndex_ + 1));

    const int waitSeconds =
        clampInt(static_cast<int>(std::lround(settings_.waitSeconds)), 3, 15);
    const QString clip = tts_->cachedClipForWord(toQ(word));
    dictationClip_ = clip;
    if (clip.isEmpty()) {
        page->setStatus(
            settings_.voiceEnabled
                ? QStringLiteral("语音不可用，%1 秒后自动下一个").arg(waitSeconds)
                : QStringLiteral("声音已关闭，%1 秒后自动下一个").arg(waitSeconds));
        advanceTimer_->start(waitSeconds * 1000);
        return;
    }

    QString error;
    double duration = tts_->playFile(clip, &error);
    if (duration <= 0.05) {
        page->setStatus(QStringLiteral("语音播放失败，%1 秒后自动下一个")
                            .arg(waitSeconds));
        advanceTimer_->start(waitSeconds * 1000);
        return;
    }

    const int repeats = clampInt(settings_.repeats, 1, 3);
    const double gap = 1.5;
    if (repeats >= 2) {
        secondPlayTimer_->start(static_cast<int>((duration + gap) * 1000.0));
    }
    if (repeats >= 3) {
        thirdPlayTimer_->start(static_cast<int>(2.0 * (duration + gap) * 1000.0));
    }
    const double advanceDelay =
        repeats * duration + (repeats - 1) * gap + static_cast<double>(waitSeconds);
    advanceTimer_->start(static_cast<int>(advanceDelay * 1000.0));
}

void MainWindow::advanceWord() {
    if (pageKind_ != PageKind::Dictation) return;
    cancelDictationTimers();
    tts_->stop();
    ++dictationIndex_;
    if (dictationIndex_ >= static_cast<int>(currentWords_.size())) {
        finishDictation();
    } else {
        playCurrentWord();
    }
}

void MainWindow::togglePause() {
    auto* page = qobject_cast<DictationPage*>(currentPage_);
    if (!page || pageKind_ != PageKind::Dictation) return;
    if (paused_) {
        paused_ = false;
        page->setPaused(false);
        playCurrentWord();
    } else {
        paused_ = true;
        cancelDictationTimers();
        tts_->stop();
        page->setPaused(true);
        page->setStatus(QStringLiteral("已暂停 · 拼音保留在屏幕上"));
        showMascotMessage(QStringLiteral("休息一下，点“继续”接着听。"));
    }
}

void MainWindow::finishDictation() {
    stopDictation();
    showPhoto();
}

// ----------------------------------------------------------------- Photo

void MainWindow::showPhoto() {
    stopDictation();
    audio_->stopBgm();
    if (currentWords_.empty()) {
        showMap();
        return;
    }

    auto* page = new PhotoPage(toQ(currentLevelLabel_), currentWords_);
    connect(page, &PhotoPage::importRequested, this, [this] {
        auto* current = qobject_cast<PhotoPage*>(currentPage_);
        if (!current) return;
        const QString file = QFileDialog::getOpenFileName(
            this, QStringLiteral("导入听写纸照片"), QString(),
            QStringLiteral("图片 (*.png *.jpg *.jpeg *.bmp *.heic);;所有文件 (*)"));
        if (file.isEmpty()) return;
        QImageReader reader(file);
        reader.setAutoTransform(true);
        const QImage image = reader.read();
        if (image.isNull()) {
            current->setStatus(
                QStringLiteral("无法读取图片：%1").arg(reader.errorString()));
            return;
        }
        current->setPhoto(
            image, QStringLiteral("已导入图片；自动方向与 OCR 将在 US-2-12 接入。"));
    });
    connect(page, &PhotoPage::analyzeRequested, this, [this] {
        if (auto* current = qobject_cast<PhotoPage*>(currentPage_)) {
            current->setStatus(QStringLiteral(
                "Windows OCR 对齐将在 US-2-12 (#127) 接入；请使用手动勾选。"));
        }
    });
    connect(page, &PhotoPage::confirmRequested, this, [this] {
        confirmPhotoResults(qobject_cast<PhotoPage*>(currentPage_));
    });
    connect(page, &PhotoPage::backRequested, this, &MainWindow::showMap);
    setPage(page, PageKind::Photo);
    showMascotMessage(
        QStringLiteral("拍照页支持手动勾选；全对就点“全部正确”再确认。"));
}

QString MainWindow::praiseFor(const std::vector<int>& statuses) const {
    QString firstCorrect;
    for (std::size_t i = 0; i < statuses.size() && i < currentWords_.size(); ++i) {
        if (statuses[i] != 0) continue;
        const QString word = toQ(currentWords_[i]);
        if (firstCorrect.isEmpty()) firstCorrect = word;
        const WordMeta* meta = book_.metaFor(currentWords_[i]);
        if (meta && (meta->risk == "高" || meta->difficulty == "较难")) {
            return QStringLiteral("“%1”这个高难度词你也写对了，真稳！").arg(word);
        }
    }
    if (!firstCorrect.isEmpty()) {
        return QStringLiteral("“%1”写得很稳，继续保持！").arg(firstCorrect);
    }
    return QStringLiteral("今天把词语都听完了，这本身就是进步。");
}

QString MainWindow::suggestionFor(const std::vector<int>& statuses) const {
    for (std::size_t i = 0; i < statuses.size() && i < currentWords_.size(); ++i) {
        if (statuses[i] == 0) continue;
        const WordMeta* meta = book_.metaFor(currentWords_[i]);
        if (meta && !meta->analysis.empty()) {
            return QStringLiteral("下次可以注意：%1").arg(toQ(meta->analysis));
        }
        return QStringLiteral("“%1”再检查一下字的结构，下次会更稳。")
            .arg(toQ(currentWords_[i]));
    }
    return QStringLiteral("保持这个节奏，明天挑战下一关吧。");
}

void MainWindow::confirmPhotoResults(PhotoPage* page) {
    if (!page || page->rowCount() == 0) {
        QMessageBox::information(this, QStringLiteral("还没有结果"),
                                 QStringLiteral("请先手动勾选每个词语的状态。"));
        return;
    }

    const std::vector<int> statuses = page->statuses();
    RoundSummary summary;
    summary.total = static_cast<int>(statuses.size());
    std::vector<MatchStatus> matchStatuses;
    matchStatuses.reserve(statuses.size());
    for (int status : statuses) {
        if (status == 0) {
            ++summary.correct;
            matchStatuses.push_back(MatchStatus::Correct);
        } else if (status == 1) {
            ++summary.wrong;
            matchStatuses.push_back(MatchStatus::Wrong);
        } else {
            ++summary.unclear;
            matchStatuses.push_back(MatchStatus::Unclear);
        }
    }
    summary.maxCombo = maxCombo(matchStatuses);

    const double accuracy = summary.total > 0
                                ? static_cast<double>(summary.correct) /
                                      static_cast<double>(summary.total)
                                : 0.0;
    double previousBest = 0.0;
    int previousStars = 0;
    if (!isReview_) {
        const auto bestIt = profile_.bestAccuracy.find(currentLevelId_);
        if (bestIt != profile_.bestAccuracy.end()) previousBest = bestIt->second;
        const auto starIt = profile_.stars.find(currentLevelId_);
        if (starIt != profile_.stars.end()) previousStars = starIt->second;
    }
    const bool alreadyThree = previousStars >= 3;
    const Reward reward = computeReward(summary, previousBest, alreadyThree);

    const int today = todayDayNumber();
    for (std::size_t i = 0; i < statuses.size() && i < currentWords_.size(); ++i) {
        WordStat& stat = profile_.words[currentWords_[i]];
        ++stat.attempts;
        if (statuses[i] == 0) {
            ++stat.correct;
            const ReviewUpdate update = applyReview(true, stat.box, today);
            stat.box = update.box;
            stat.nextReviewDay = update.nextReviewDay;
        } else if (statuses[i] == 1) {
            ++stat.wrong;
            const ReviewUpdate update = applyReview(false, stat.box, today);
            stat.box = update.box;
            stat.nextReviewDay = update.nextReviewDay;
        } else {
            stat.nextReviewDay = today + 1;
        }
    }

    profile_.xp += reward.xp;
    profile_.coins += reward.coins;
    if (!isReview_) {
        profile_.stars[currentLevelId_] = std::max(previousStars, reward.stars);
        profile_.bestAccuracy[currentLevelId_] =
            std::max(previousBest, accuracy);
    }

    SessionRecord record;
    record.levelId = isReview_ ? "review" : currentLevelId_;
    record.date = todayIsoDate();
    record.total = summary.total;
    record.correct = summary.correct;
    record.wrong = summary.wrong;
    record.unclear = summary.unclear;
    record.stars = reward.stars;
    profile_.sessions.push_back(record);

    std::string saveError;
    if (!progress_.save(profile_, &saveError)) {
        qWarning("save progress failed: %s", saveError.c_str());
    }
    updateStats();

    lastReward_ = reward;
    lastSummary_ = summary;
    lastLevelId_ = isReview_ ? "review" : currentLevelId_;
    lastPraise_ = praiseFor(statuses);
    lastSuggestion_ = suggestionFor(statuses);
    showResult();
}

// ---------------------------------------------------------------- Result

void MainWindow::showResult() {
    auto* page = new ResultPage(
        lastReward_.stars, lastReward_.xp, lastReward_.coins, lastReward_.combo,
        lastSummary_.correct, lastSummary_.total, lastPraise_, lastSuggestion_);
    connect(page, &ResultPage::nextRequested, this, &MainWindow::nextLevel);
    connect(page, &ResultPage::retryRequested, this, &MainWindow::retryLevel);
    connect(page, &ResultPage::errorsRequested, this, &MainWindow::showErrors);
    connect(page, &ResultPage::mapRequested, this, &MainWindow::showMap);
    setPage(page, PageKind::Result);
    audio_->playSfx(lastReward_.stars >= 3 ? QStringLiteral("levelup")
                                           : QStringLiteral("correct"));
    audio_->playBgm();
    showMascotMessage(lastReward_.stars >= 3
                          ? QStringLiteral("三星通关！方块能量满格，太稳了！")
                          : QStringLiteral("写完就是进步，看看下次怎么更稳。"));
}

void MainWindow::nextLevel() {
    if (lastLevelId_ == "review") {
        showMap();
        return;
    }
    for (std::size_t i = 0; i < lessonRefs_.size(); ++i) {
        const Unit& unit =
            book_.units[static_cast<std::size_t>(lessonRefs_[i].unitIndex)];
        const std::string levelId =
            std::to_string(unit.unit) + "-" +
            std::to_string(lessonRefs_[i].sectionIndex);
        if (levelId == lastLevelId_) {
            if (i + 1 < lessonRefs_.size()) {
                startLevel(static_cast<int>(i + 1));
            } else {
                showMap();
            }
            return;
        }
    }
    showMap();
}

void MainWindow::retryLevel() {
    if (isReview_) {
        startReview();
        return;
    }
    for (std::size_t i = 0; i < lessonRefs_.size(); ++i) {
        const Unit& unit =
            book_.units[static_cast<std::size_t>(lessonRefs_[i].unitIndex)];
        const std::string levelId =
            std::to_string(unit.unit) + "-" +
            std::to_string(lessonRefs_[i].sectionIndex);
        if (levelId == lastLevelId_) {
            startLevel(static_cast<int>(i));
            return;
        }
    }
    showMap();
}

// ---------------------------------------------------------------- Errors

void MainWindow::showErrors() {
    stopDictation();
    std::vector<std::pair<std::string, WordStat>> errors;
    for (const auto& [word, stat] : profile_.words) {
        if (stat.wrong > 0) errors.emplace_back(word, stat);
    }
    std::stable_sort(errors.begin(), errors.end(), [this](const auto& a, const auto& b) {
        return reviewBefore(book_, a.first, a.second, b.first, b.second);
    });

    std::vector<ErrorEntry> entries;
    entries.reserve(errors.size());
    for (const auto& [word, stat] : errors) {
        ErrorEntry entry;
        entry.word = toQ(word);
        entry.wrong = stat.wrong;
        entry.box = stat.box;
        const WordMeta* meta = book_.metaFor(word);
        if (meta) entry.analysis = toQ(meta->analysis);
        entries.push_back(std::move(entry));
    }

    auto* page = new ErrorsPage(entries);
    connect(page, &ErrorsPage::reviewRequested, this, &MainWindow::startReview);
    connect(page, &ErrorsPage::mapRequested, this, &MainWindow::showMap);
    setPage(page, PageKind::Errors);
    audio_->playBgm();
    showMascotMessage(
        entries.empty()
            ? QStringLiteral("还没有错词，先去闯一关吧！")
            : QStringLiteral("这些词再见面就会变简单，先复习一遍吧。"));
}

void MainWindow::startReview() {
    std::vector<std::pair<std::string, WordStat>> errors;
    for (const auto& [word, stat] : profile_.words) {
        if (stat.wrong > 0) errors.emplace_back(word, stat);
    }
    std::stable_sort(errors.begin(), errors.end(), [this](const auto& a, const auto& b) {
        return reviewBefore(book_, a.first, a.second, b.first, b.second);
    });
    if (errors.empty()) {
        QMessageBox::information(
            this, QStringLiteral("还没有错词"),
            QStringLiteral("先去闯一关，错词会自动进入这里。"));
        return;
    }

    currentWords_.clear();
    currentMetas_.clear();
    currentLevelId_ = "review";
    currentLevelLabel_ = "错词复习";
    currentUnitName_ = "错词本";
    isReview_ = true;
    for (std::size_t i = 0; i < errors.size() && i < 10; ++i) {
        currentWords_.push_back(errors[i].first);
        const WordMeta* meta = book_.metaFor(errors[i].first);
        if (meta) {
            currentMetas_.push_back(*meta);
        } else {
            WordMeta fallback;
            fallback.word = errors[i].first;
            currentMetas_.push_back(std::move(fallback));
        }
    }
    showDictation();
}

// -------------------------------------------------------------- Settings

void MainWindow::showSettings() {
    stopDictation();
    auto* page = new SettingsPage;
    page->setSettings(settings_);
    page->setDataPath(pathQ(paths_.supportDir));
    page->setDataStatus(QStringLiteral("设置会自动保存到 settings.json。"));

    connect(page, &SettingsPage::settingsChanged, this, [this, page] {
        settings_ = page->collect();
        persistAndApplySettings();
    });
    connect(page, &SettingsPage::probeGatewayRequested, this, [this, page] {
        settings_ = page->collect();
        persistAndApplySettings();
        runGatewayProbe(page);
    });
    connect(page, &SettingsPage::previewVoiceRequested, this, [this, page] {
        settings_ = page->collect();
        persistAndApplySettings();
        runVoicePreview(page);
    });
    connect(page, &SettingsPage::openDataFolderRequested, this, [this] {
        QDesktopServices::openUrl(
            QUrl::fromLocalFile(pathQ(paths_.supportDir)));
    });
    connect(page, &SettingsPage::cleanTtsCacheRequested, this, [this, page] {
        const auto answer = QMessageBox::question(
            this, QStringLiteral("清理语音缓存"),
            QStringLiteral("将删除已缓存的语音 WAV/AIFF 文件，下次听写会重新生成。"
                           "继续吗？"),
            QMessageBox::Yes | QMessageBox::No, QMessageBox::No);
        if (answer != QMessageBox::Yes) return;
        QDir dir(pathQ(paths_.supportDir / "tts"));
        int removed = 0;
        for (const QFileInfo& info : dir.entryInfoList(QDir::Files)) {
            if (info.suffix().compare(QStringLiteral("wav"), Qt::CaseInsensitive) == 0 ||
                info.suffix().compare(QStringLiteral("aiff"), Qt::CaseInsensitive) == 0) {
                if (QFile::remove(info.absoluteFilePath())) ++removed;
            }
        }
        page->setDataStatus(
            QStringLiteral("已清理 %1 个语音缓存文件。").arg(removed));
    });
    connect(page, &SettingsPage::cleanPhotosRequested, this, [this, page] {
        const auto answer = QMessageBox::question(
            this, QStringLiteral("清理照片"),
            QStringLiteral("将删除数据目录 photos/ 下的照片副本，继续吗？"),
            QMessageBox::Yes | QMessageBox::No, QMessageBox::No);
        if (answer != QMessageBox::Yes) return;
        QDir dir(pathQ(paths_.supportDir / "photos"));
        int removed = 0;
        for (const QFileInfo& info : dir.entryInfoList(QDir::Files)) {
            if (QFile::remove(info.absoluteFilePath())) ++removed;
        }
        page->setDataStatus(QStringLiteral("已清理 %1 张照片。").arg(removed));
    });
    connect(page, &SettingsPage::resetSettingsRequested, this, [this, page] {
        const auto answer = QMessageBox::question(
            this, QStringLiteral("重置设置"),
            QStringLiteral("将语音、音量、网关等设置恢复为默认值，继续吗？"),
            QMessageBox::Yes | QMessageBox::No, QMessageBox::No);
        if (answer != QMessageBox::Yes) return;
        settings_ = AppSettings{};
        settings_.clampToValidRange();
        std::string error;
        if (!settingsStore_.save(settings_, &error)) {
            page->setDataStatus(QStringLiteral("保存失败：%1").arg(toQ(error)));
        }
        applySettings();
        page->setSettings(settings_);
        page->setDataStatus(QStringLiteral("已恢复默认设置。"));
    });

    setPage(page, PageKind::Settings);
    audio_->playBgm();
    showMascotMessage(QStringLiteral("设置会自动保存；网关失败会自动回退到离线语音。"));
}

void MainWindow::runGatewayProbe(SettingsPage* page) {
    page->setBusy(true);
    page->setGatewayStatus(QStringLiteral("正在检测局域网语音服务…"));
    const QPointer<SettingsPage> guard(page);
    auto* watcher = new QFutureWatcher<QPair<bool, QString>>(this);
    connect(watcher, &QFutureWatcher<QPair<bool, QString>>::finished, this,
            [watcher, guard] {
                const QPair<bool, QString> result = watcher->result();
                watcher->deleteLater();
                if (!guard) return;
                guard->setBusy(false);
                guard->setGatewayStatus(
                    result.first
                        ? result.second
                        : QStringLiteral("检测失败：%1").arg(result.second));
            });
    watcher->setFuture(QtConcurrent::run([this] {
        QString summary;
        QString error;
        const bool ok = tts_->probeGateway(&summary, &error);
        return qMakePair(ok, ok ? summary : error);
    }));
}

void MainWindow::runVoicePreview(SettingsPage* page) {
    page->setBusy(true);
    page->setPreviewStatus(QStringLiteral("正在生成试听…"));
    const QPointer<SettingsPage> guard(page);
    auto* watcher = new QFutureWatcher<QPair<QString, QString>>(this);
    connect(watcher, &QFutureWatcher<QPair<QString, QString>>::finished, this,
            [this, watcher, guard] {
                const QPair<QString, QString> result = watcher->result();
                watcher->deleteLater();
                if (!guard || currentPage_ != guard.data()) return;
                guard->setBusy(false);
                if (result.first.isEmpty()) {
                    guard->setPreviewStatus(
                        QStringLiteral("试听失败：%1").arg(result.second));
                    return;
                }
                const double duration = tts_->playFile(result.first);
                guard->setPreviewStatus(
                    duration > 0.0
                        ? QStringLiteral("正在试听“奇观”…")
                        : QStringLiteral("试听失败：无法播放生成的音频。"));
            });
    watcher->setFuture(QtConcurrent::run([this] {
        QString error;
        const QString path = tts_->prepareWord(QStringLiteral("奇观"), &error);
        return qMakePair(path, path.isEmpty() ? error : QString());
    }));
}

// ----------------------------------------------------------------- Smoke

void MainWindow::runSmoke() {
    qInfo("Qt UI smoke: start");
    showMap();
    if (!lessonRefs_.empty()) startLevel(0);
    qInfo("Qt UI smoke: map + briefing");

    if (!currentWords_.empty()) {
        auto* dictation =
            new DictationPage(static_cast<int>(currentWords_.size()),
                              settings_.repeats);
        dictation->setProgress(1, static_cast<int>(currentWords_.size()));
        const auto it = pinyin_.find(currentWords_.front());
        dictation->setPinyin(it != pinyin_.end() ? toQ(it->second)
                                                 : QStringLiteral("…"));
        dictation->setStatus(QStringLiteral("smoke"));
        setPage(dictation, PageKind::Dictation);
    }

    auto* photo = new PhotoPage(toQ(currentLevelLabel_), currentWords_);
    photo->setStatus(QStringLiteral("smoke"));
    setPage(photo, PageKind::Photo);

    std::vector<ErrorEntry> entries;
    for (const auto& [word, stat] : profile_.words) {
        if (stat.wrong > 0) {
            ErrorEntry entry;
            entry.word = toQ(word);
            entry.wrong = stat.wrong;
            entry.box = stat.box;
            entries.push_back(std::move(entry));
        }
    }
    setPage(new ErrorsPage(entries), PageKind::Errors);

    auto* settings = new SettingsPage;
    settings->setSettings(settings_);
    settings->setDataPath(pathQ(paths_.supportDir));
    settings->setDataStatus(QStringLiteral("smoke"));
    setPage(settings, PageKind::Settings);

    setPage(new ResultPage(3, 30, 10, 5, 10, 10,
                           QStringLiteral("写得很稳，继续保持！"),
                           QStringLiteral("明天挑战下一关吧。")),
            PageKind::Result);

    showMap();
    qInfo("Qt UI smoke: map/briefing/dictation/photo/errors/settings/result built");
}

}  // namespace ywd::qt
