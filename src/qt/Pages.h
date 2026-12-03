#pragma once

#include <QString>
#include <QWidget>

#include <string>
#include <vector>

#include "Models.h"
#include "SettingsRepository.h"

class QComboBox;
class QCheckBox;
class QImage;
class QLabel;
class QLineEdit;
class QPlainTextEdit;
class QProgressBar;
class QPushButton;
class QSlider;
class QTableWidget;

namespace ywd::qt {

using platform::AppSettings;

class MapPage : public QWidget {
    Q_OBJECT

public:
    MapPage(const WordBook& book, const GameProfile& profile,
            QWidget* parent = nullptr);

signals:
    void lessonSelected(int flatIndex);
};

class BriefingPage : public QWidget {
    Q_OBJECT

public:
    BriefingPage(const QString& levelLabel, const QString& unitName, int wordCount,
                 int repeats, const QString& code, QWidget* parent = nullptr);

signals:
    void runRequested();
    void backRequested();
    void printRequested();
};

class DictationPage : public QWidget {
    Q_OBJECT

public:
    DictationPage(int totalWords, int repeats, QWidget* parent = nullptr);

    void setProgress(int index, int total);
    void setPinyin(const QString& pinyin);
    void setStatus(const QString& status);
    void setPaused(bool paused);
    void setControlsEnabled(bool enabled);

signals:
    void replayRequested();
    void pauseRequested();
    void skipRequested();
    void finishRequested();

private:
    QLabel* progressLabel_ = nullptr;
    QLabel* pinyinLabel_ = nullptr;
    QLabel* statusLabel_ = nullptr;
    QProgressBar* progress_ = nullptr;
    QPushButton* pauseButton_ = nullptr;
    std::vector<QPushButton*> controls_;
};

class PhotoPage : public QWidget {
    Q_OBJECT

public:
    PhotoPage(const QString& levelLabel, const std::vector<std::string>& words,
              QWidget* parent = nullptr);

    void setStatus(const QString& status);
    void setPhoto(const QImage& image, const QString& info);
    std::vector<int> statuses() const;
    int rowCount() const;

signals:
    void importRequested();
    void analyzeRequested();
    void confirmRequested();
    void backRequested();

private:
    void markAllCorrect();
    QString recognizedAt(int row) const;

    QLabel* preview_ = nullptr;
    QLabel* statusLabel_ = nullptr;
    QTableWidget* table_ = nullptr;
    QPushButton* confirmButton_ = nullptr;
    std::vector<QString> expected_;
    std::vector<QString> recognized_;
};

class ResultPage : public QWidget {
    Q_OBJECT

public:
    ResultPage(int stars, int xp, int coins, int combo, int correct, int total,
               const QString& praise, const QString& suggestion,
               QWidget* parent = nullptr);

signals:
    void nextRequested();
    void retryRequested();
    void errorsRequested();
    void mapRequested();
};

struct ErrorEntry {
    QString word;
    int wrong = 0;
    int box = 1;
    QString analysis;
};

class ErrorsPage : public QWidget {
    Q_OBJECT

public:
    explicit ErrorsPage(const std::vector<ErrorEntry>& entries,
                        QWidget* parent = nullptr);

signals:
    void reviewRequested();
    void mapRequested();
};

class SettingsPage : public QWidget {
    Q_OBJECT

public:
    explicit SettingsPage(QWidget* parent = nullptr);

    void setSettings(const AppSettings& settings);
    AppSettings collect() const;
    void setDataPath(const QString& path);
    void setGatewayStatus(const QString& status);
    void setPreviewStatus(const QString& status);
    void setDataStatus(const QString& status);
    void setBusy(bool busy);

signals:
    void settingsChanged();
    void probeGatewayRequested();
    void previewVoiceRequested();
    void openDataFolderRequested();
    void cleanTtsCacheRequested();
    void cleanPhotosRequested();
    void resetSettingsRequested();

private:
    void updateValueLabels();
    void notifyChanged();
    void syncGatewayControls();

    bool updating_ = false;

    QSlider* rateSlider_ = nullptr;
    QSlider* pitchSlider_ = nullptr;
    QSlider* waitSlider_ = nullptr;
    QComboBox* repeatsCombo_ = nullptr;
    QLabel* rateValue_ = nullptr;
    QLabel* pitchValue_ = nullptr;
    QLabel* waitValue_ = nullptr;

    QCheckBox* voiceEnabled_ = nullptr;
    QCheckBox* sfxEnabled_ = nullptr;
    QCheckBox* musicEnabled_ = nullptr;
    QCheckBox* focusMode_ = nullptr;
    QSlider* voiceVolume_ = nullptr;
    QSlider* bgmVolume_ = nullptr;
    QSlider* sfxVolume_ = nullptr;
    QLabel* voiceVolumeValue_ = nullptr;
    QLabel* bgmVolumeValue_ = nullptr;
    QLabel* sfxVolumeValue_ = nullptr;

    QComboBox* profileCombo_ = nullptr;
    QCheckBox* edgeCacheEnabled_ = nullptr;
    QCheckBox* gatewayEnabled_ = nullptr;
    QLineEdit* gatewayUrl_ = nullptr;
    QComboBox* gatewayVoice_ = nullptr;
    QPushButton* probeButton_ = nullptr;
    QPushButton* previewButton_ = nullptr;
    QLabel* gatewayStatus_ = nullptr;
    QLabel* previewStatus_ = nullptr;

    QLabel* dataPath_ = nullptr;
    QLabel* dataStatus_ = nullptr;
};

}  // namespace ywd::qt
