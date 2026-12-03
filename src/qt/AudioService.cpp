#include "AudioService.h"

#include <QAudioOutput>
#include <QDir>
#include <QFile>
#include <QMediaPlayer>
#include <QUrl>

#include <algorithm>

namespace ywd::qt {

AudioService::AudioService(QString assetsDirectory, QObject* parent)
    : QObject(parent), directory_(std::move(assetsDirectory) + QStringLiteral("/audio")) {
    bgm_ = new QMediaPlayer(this);
    bgmOutput_ = new QAudioOutput(this);
    bgm_->setAudioOutput(bgmOutput_);
    bgm_->setLoops(QMediaPlayer::Infinite);

    sfx_ = new QMediaPlayer(this);
    sfxOutput_ = new QAudioOutput(this);
    sfx_->setAudioOutput(sfxOutput_);
}

AudioService::~AudioService() = default;

void AudioService::applySettings(bool musicEnabled, bool sfxEnabled,
                                 double bgmVolume, double sfxVolume) {
    musicEnabled_ = musicEnabled;
    sfxEnabled_ = sfxEnabled;
    bgmOutput_->setVolume(std::clamp(bgmVolume, 0.0, 1.0));
    sfxOutput_->setVolume(std::clamp(sfxVolume, 0.0, 1.0));
    if (!musicEnabled_) stopBgm();
}

void AudioService::playBgm() {
    if (!musicEnabled_) return;
    const QString path = QDir(directory_).filePath(QStringLiteral("bgm.wav"));
    if (!QFile::exists(path)) return;
    if (bgm_->playbackState() == QMediaPlayer::PlayingState) return;
    if (bgm_->source().isEmpty() || bgm_->source().toLocalFile() != path) {
        bgm_->setSource(QUrl::fromLocalFile(path));
    }
    bgm_->play();
}

void AudioService::stopBgm() {
    if (!bgm_) return;
    bgm_->stop();
}

void AudioService::playSfx(const QString& name) {
    if (!sfxEnabled_ || name.isEmpty()) return;
    const QString path =
        QDir(directory_).filePath(name + QStringLiteral(".wav"));
    if (!QFile::exists(path)) return;
    sfx_->stop();
    sfx_->setSource(QUrl::fromLocalFile(path));
    sfx_->play();
}

}  // namespace ywd::qt
