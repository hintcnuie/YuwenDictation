#pragma once

#include <QObject>
#include <QString>

class QAudioOutput;
class QMediaPlayer;

namespace ywd::qt {

// Qt port of src/services/AudioService.mm (BGM loop + one-shot SFX).
class AudioService : public QObject {
    Q_OBJECT

public:
    explicit AudioService(QString assetsDirectory, QObject* parent = nullptr);
    ~AudioService() override;

    void applySettings(bool musicEnabled, bool sfxEnabled, double bgmVolume,
                       double sfxVolume);
    void playBgm();
    void stopBgm();
    void playSfx(const QString& name);

private:
    QString directory_;
    QMediaPlayer* bgm_ = nullptr;
    QMediaPlayer* sfx_ = nullptr;
    QAudioOutput* bgmOutput_ = nullptr;
    QAudioOutput* sfxOutput_ = nullptr;
    bool musicEnabled_ = false;
    bool sfxEnabled_ = true;
};

}  // namespace ywd::qt
