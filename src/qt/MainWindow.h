#pragma once

#include <QMainWindow>
#include <QString>

#include <filesystem>
#include <map>
#include <string>
#include <utility>
#include <vector>

#include "Models.h"
#include "ProgressRepository.h"
#include "ScoreRules.h"
#include "SettingsRepository.h"

class QCheckBox;
class QLabel;
class QTimer;
class QToolButton;
class QVBoxLayout;

namespace ywd::qt {

using platform::AppSettings;
using platform::ProgressRepository;
using platform::SettingsRepository;

class AudioService;
class BriefingPage;
class DictationPage;
class PhotoPage;
class SettingsPage;
class SpeechService;

struct QtAppPaths {
    std::filesystem::path dataDir;
    std::filesystem::path assetsDir;
    std::filesystem::path imagesDir;
    std::filesystem::path supportDir;
};

class MainWindow : public QMainWindow {
    Q_OBJECT

public:
    explicit MainWindow(QtAppPaths paths, bool smokeMode = false,
                        QWidget* parent = nullptr);
    ~MainWindow() override;

    bool initialize(QString* error);
    void runSmoke();

private:
    enum class PageKind { None, Map, Briefing, Dictation, Photo, Result, Errors, Settings };
    struct LessonRef {
        int unitIndex = 0;
        int sectionIndex = 0;
    };

    void buildShell();
    void applySettings();
    void persistAndApplySettings();
    void updateTtsConfig();
    void updateStats();
    void showMascotMessage(const QString& message);
    void setPage(QWidget* page, PageKind kind);
    void showDataError(const QString& message);

    void stopDictation();
    void cancelDictationTimers();

    void showMap();
    void showBriefing();
    void showDictation();
    void showPhoto();
    void showResult();
    void showErrors();
    void showSettings();

    void startLevel(int flatIndex);
    void prepareClips();
    void startDictation();
    void playCurrentWord();
    void advanceWord();
    void togglePause();
    void finishDictation();
    void startReview();

    void confirmPhotoResults(PhotoPage* page);
    QString praiseFor(const std::vector<int>& statuses) const;
    QString suggestionFor(const std::vector<int>& statuses) const;
    void nextLevel();
    void retryLevel();

    void runGatewayProbe(SettingsPage* page);
    void runVoicePreview(SettingsPage* page);

    QtAppPaths paths_;
    bool smokeMode_ = false;

    WordBook book_;
    GameProfile profile_;
    AppSettings settings_;
    std::vector<LessonRef> lessonRefs_;
    std::map<std::string, std::string> pinyin_;

    ProgressRepository progress_;
    SettingsRepository settingsStore_;
    SpeechService* tts_ = nullptr;
    AudioService* audio_ = nullptr;

    QWidget* pageHost_ = nullptr;
    QVBoxLayout* pageHostLayout_ = nullptr;
    QWidget* currentPage_ = nullptr;
    PageKind pageKind_ = PageKind::None;

    QLabel* statsLabel_ = nullptr;
    QToolButton* mascot_ = nullptr;
    QLabel* bubble_ = nullptr;
    QTimer* bubbleTimer_ = nullptr;
    QCheckBox* soundCheckbox_ = nullptr;
    QCheckBox* musicCheckbox_ = nullptr;

    QTimer* secondPlayTimer_ = nullptr;
    QTimer* thirdPlayTimer_ = nullptr;
    QTimer* advanceTimer_ = nullptr;
    QString dictationClip_;
    int dictationIndex_ = 0;
    bool paused_ = false;

    std::string currentLevelId_;
    std::string currentLevelLabel_;
    std::string currentUnitName_;
    std::vector<std::string> currentWords_;
    std::vector<WordMeta> currentMetas_;
    bool isReview_ = false;

    Reward lastReward_;
    RoundSummary lastSummary_;
    std::string lastLevelId_;
    QString lastPraise_;
    QString lastSuggestion_;
};

}  // namespace ywd::qt
