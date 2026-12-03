#pragma once

#include <QDateTime>
#include <QMutex>
#include <QObject>
#include <QString>

class QAudioOutput;
class QMediaPlayer;

namespace ywd::qt {

struct SpeechConfig {
    bool muted = false;
    int rate = 145;
    int pitch = 48;
    double volume = 1.0;
    bool edgeCacheEnabled = true;
    QString voiceProfile = QStringLiteral("xiaoyi");
    bool gatewayEnabled = false;
    QString gatewayBaseUrl = QStringLiteral("http://192.168.50.249:8080");
    QString gatewayVoice = QStringLiteral("girl_real");
    QString cacheDir;
};

// Qt port of src/services/TtsService.mm:
//   gateway cache -> live LAN POST /tts -> Edge cache -> local system voice.
// Cache keys are byte-identical to the macOS app, so a shared tts directory
// (including the pre-generated 220-word packs) is reused as-is.
class SpeechService : public QObject {
    Q_OBJECT

public:
    explicit SpeechService(QString cacheDir, QObject* parent = nullptr);
    ~SpeechService() override;

    void setConfig(const SpeechConfig& config);
    SpeechConfig config() const;

    // Blocking; call from a worker thread when possible (network + process).
    QString prepareWord(const QString& word, QString* error = nullptr);

    // Cache-only lookup (no network, no synthesis); used by the dictation
    // timers after the prefetch pass has finished.
    QString cachedClipForWord(const QString& word) const;
    QString gatewayCachedPathForWord(const QString& word) const;
    bool fetchGatewayWord(const QString& word, bool force,
                          QString* error = nullptr);
    bool probeGateway(QString* summary, QString* error = nullptr) const;

    // Starts playback and returns the clip length in seconds. Returns 0.0 when
    // muted; the caller should still keep dictation timing.
    double playFile(const QString& path, QString* error = nullptr);
    void stop();

private:
    QString synthesizeLocal(const QString& word, const SpeechConfig& config,
                            const QString& wavPath, QString* error) const;
    bool coolingDown(const QString& base) const;
    void startCooldown(const QString& base);

    mutable QMutex mutex_;
    SpeechConfig config_;
    QMediaPlayer* player_ = nullptr;
    QAudioOutput* output_ = nullptr;
    mutable QDateTime cooldownUntil_;
    mutable QString cooldownBase_;
};

}  // namespace ywd::qt
