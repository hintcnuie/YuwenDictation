#include "SpeechService.h"

#include <QAudioOutput>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMediaPlayer>
#include <QMutexLocker>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QProcess>
#include <QSaveFile>
#include <QStringList>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <cmath>
#include <string_view>

#include "CacheKeys.h"
#include "VoiceProfiles.h"
#include "Widgets.h"

namespace ywd::qt {
namespace {

constexpr int kGatewayTimeoutMs = 12000;
constexpr int kProbeTimeoutMs = 5000;
constexpr int kCooldownSeconds = 60;

QByteArray syncHttp(const QUrl& url, const QByteArray& verb,
                    const QByteArray& body, int timeoutMs, int* status,
                    QString* error) {
    QNetworkAccessManager manager;
    QNetworkRequest request(url);
    request.setHeader(QNetworkRequest::ContentTypeHeader,
                      QStringLiteral("application/json"));
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);

    QNetworkReply* reply = nullptr;
    if (verb == "POST") {
        reply = manager.post(request, body);
    } else {
        reply = manager.get(request);
    }

    QEventLoop loop;
    QTimer timer;
    timer.setSingleShot(true);
    QObject::connect(&timer, &QTimer::timeout, &loop, &QEventLoop::quit);
    QObject::connect(reply, &QNetworkReply::finished, &loop, &QEventLoop::quit);
    timer.start(timeoutMs);
    loop.exec();

    const bool timedOut = !reply->isFinished();
    if (timedOut) reply->abort();

    if (status) {
        *status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    }
    if (timedOut) {
        if (error) *error = QStringLiteral("请求超时");
        return {};
    }
    if (reply->error() != QNetworkReply::NoError) {
        if (error) *error = reply->errorString();
        return {};
    }
    return reply->readAll();
}

qint64 readLe32(const QByteArray& bytes, int offset) {
    if (bytes.size() < offset + 4) return 0;
    return static_cast<qint64>(static_cast<quint8>(bytes[offset])) |
           (static_cast<qint64>(static_cast<quint8>(bytes[offset + 1])) << 8) |
           (static_cast<qint64>(static_cast<quint8>(bytes[offset + 2])) << 16) |
           (static_cast<qint64>(static_cast<quint8>(bytes[offset + 3])) << 24);
}

double wavDurationSeconds(const QString& path) {
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return -1.0;
    const QByteArray header = file.read(12);
    if (header.size() < 12 || header.left(4) != "RIFF" || header.mid(8, 4) != "WAVE") {
        return -1.0;
    }
    qint64 byteRate = 0;
    qint64 dataSize = 0;
    while (!file.atEnd()) {
        const QByteArray chunk = file.read(8);
        if (chunk.size() < 8) break;
        const qint64 size = readLe32(chunk, 4);
        if (chunk.left(4) == "fmt ") {
            const QByteArray format = file.read(size);
            if (format.size() >= 12) byteRate = readLe32(format, 8);
        } else if (chunk.left(4) == "data") {
            dataSize = size;
            break;
        } else {
            file.seek(file.pos() + size + (size & 1));
        }
    }
    if (byteRate <= 0 || dataSize <= 0) return -1.0;
    return static_cast<double>(dataSize) / static_cast<double>(byteRate);
}

[[maybe_unused]] QString shellQuotePowerShell(const QString& value) {
    QString escaped = value;
    escaped.replace(QLatin1Char('\''), QStringLiteral("''"));
    return escaped;
}

}  // namespace

SpeechService::SpeechService(QString cacheDir, QObject* parent)
    : QObject(parent) {
    config_.cacheDir = std::move(cacheDir);
    QDir().mkpath(config_.cacheDir);

    player_ = new QMediaPlayer(this);
    output_ = new QAudioOutput(this);
    player_->setAudioOutput(output_);
    output_->setVolume(config_.volume);
}

SpeechService::~SpeechService() = default;

void SpeechService::setConfig(const SpeechConfig& config) {
    QMutexLocker locker(&mutex_);
    const QString previousCacheDir = config_.cacheDir;
    config_ = config;
    if (config_.cacheDir.isEmpty()) config_.cacheDir = previousCacheDir;
    config_.rate = std::clamp(config_.rate, 100, 220);
    config_.pitch = std::clamp(config_.pitch, 30, 80);
    config_.volume = std::clamp(config_.volume, 0.0, 1.0);
    output_->setVolume(config_.volume);
}

SpeechConfig SpeechService::config() const {
    QMutexLocker locker(&mutex_);
    return config_;
}

bool SpeechService::coolingDown(const QString& base) const {
    QMutexLocker locker(&mutex_);
    if (cooldownUntil_.isValid() && cooldownUntil_ > QDateTime::currentDateTime() &&
        cooldownBase_ == base) {
        return true;
    }
    return false;
}

void SpeechService::startCooldown(const QString& base) {
    QMutexLocker locker(&mutex_);
    cooldownUntil_ = QDateTime::currentDateTime().addSecs(kCooldownSeconds);
    cooldownBase_ = base;
}

QString SpeechService::gatewayCachedPathForWord(const QString& word) const {
    const SpeechConfig current = config();
    if (!current.gatewayEnabled || word.isEmpty()) return {};
    const std::string key = ywd::platform::gatewayCacheKey(
        toStd(word), toStd(current.gatewayVoice), current.rate, current.pitch);
    return QDir(current.cacheDir).filePath(QString::fromStdString(key + ".wav"));
}

QString SpeechService::cachedClipForWord(const QString& word) const {
    if (word.isEmpty()) return {};
    const SpeechConfig current = config();
    if (current.gatewayEnabled) {
        const QString gatewayPath = gatewayCachedPathForWord(word);
        if (!gatewayPath.isEmpty() && QFile::exists(gatewayPath)) return gatewayPath;
    }
    if (current.edgeCacheEnabled) {
        const std::string key = ywd::platform::edgeCacheKey(
            toStd(word), toStd(current.voiceProfile), current.rate, current.pitch);
        const QString edgePath =
            QDir(current.cacheDir).filePath(QString::fromStdString(key + ".wav"));
        if (QFile::exists(edgePath)) return edgePath;
    }
    const std::string localKey =
        ywd::platform::localCacheKey(toStd(word), current.rate, current.pitch);
    const QString localPath =
        QDir(current.cacheDir).filePath(QString::fromStdString(localKey + ".wav"));
    return QFile::exists(localPath) ? localPath : QString();
}

QString SpeechService::prepareWord(const QString& word, QString* error) {
    if (word.isEmpty()) {
        if (error) *error = QStringLiteral("词语为空");
        return {};
    }
    const SpeechConfig current = config();
    if (current.muted) {
        // Do not touch the network or the system voice when sound is off; the
        // dictation page keeps advancing on its timer.
        if (error) *error = QStringLiteral("声音已关闭");
        return {};
    }
    QDir().mkpath(current.cacheDir);

    if (current.gatewayEnabled) {
        const QString gatewayPath = gatewayCachedPathForWord(word);
        if (!gatewayPath.isEmpty() && QFile::exists(gatewayPath)) {
            return gatewayPath;
        }
        QString ignored;
        if (fetchGatewayWord(word, false, &ignored) &&
            !gatewayPath.isEmpty() && QFile::exists(gatewayPath)) {
            return gatewayPath;
        }
    }

    if (current.edgeCacheEnabled) {
        const std::string key = ywd::platform::edgeCacheKey(
            toStd(word), toStd(current.voiceProfile), current.rate, current.pitch);
        const QString edgePath =
            QDir(current.cacheDir).filePath(QString::fromStdString(key + ".wav"));
        if (QFile::exists(edgePath)) return edgePath;
    }

    const std::string localKey =
        ywd::platform::localCacheKey(toStd(word), current.rate, current.pitch);
    const QString localPath =
        QDir(current.cacheDir).filePath(QString::fromStdString(localKey + ".wav"));
    if (QFile::exists(localPath)) return localPath;

    return synthesizeLocal(word, current, localPath, error);
}

bool SpeechService::fetchGatewayWord(const QString& word, bool force,
                                     QString* error) {
    const SpeechConfig current = config();
    if (!current.gatewayEnabled) {
        if (error) *error = QStringLiteral("局域网语音网关未启用");
        return false;
    }
    const std::string normalized =
        ywd::platform::normalizeGatewayBaseUrl(toStd(current.gatewayBaseUrl));
    if (normalized.empty()) {
        if (error) *error = QStringLiteral("局域网语音网关地址无效");
        return false;
    }
    const QString base = QString::fromStdString(normalized);
    const QString wavPath = gatewayCachedPathForWord(word);
    if (wavPath.isEmpty()) {
        if (error) *error = QStringLiteral("无法确定语音缓存路径");
        return false;
    }
    if (!force && QFile::exists(wavPath)) return true;
    if (!force && coolingDown(base)) {
        if (error) *error = QStringLiteral("局域网语音服务暂时不可用，稍后自动重试");
        return false;
    }

    QJsonObject payload;
    payload.insert(QStringLiteral("text"), word + QStringLiteral("。"));
    payload.insert(QStringLiteral("voice"),
                   QString::fromStdString(ywd::platform::normalizeGatewayVoice(
                       toStd(current.gatewayVoice))));
    payload.insert(QStringLiteral("speed"), 1.0);
    payload.insert(QStringLiteral("duration_factor"),
                   ywd::platform::gatewayDurationFactor(current.rate));
    payload.insert(QStringLiteral("lang"), QStringLiteral("ZH"));
    payload.insert(QStringLiteral("cache"), true);
    const QByteArray body = QJsonDocument(payload).toJson(QJsonDocument::Compact);

    int status = 0;
    QString netError;
    const QByteArray audio = syncHttp(QUrl(base + QStringLiteral("/tts")),
                                      QByteArrayLiteral("POST"), body,
                                      kGatewayTimeoutMs, &status, &netError);
    if (audio.isEmpty()) {
        startCooldown(base);
        if (error) {
            *error = netError.isEmpty()
                         ? QStringLiteral("无法连接局域网语音服务")
                         : QStringLiteral("无法连接局域网语音服务：") + netError;
        }
        return false;
    }
    if (status != 200) {
        startCooldown(base);
        if (error) {
            QString detail = QString::fromUtf8(audio.left(200)).trimmed();
            *error = QStringLiteral("局域网语音服务返回 HTTP %1 %2")
                         .arg(status)
                         .arg(detail);
        }
        return false;
    }
    if (!ywd::platform::looksLikeWav(
            std::string_view(audio.constData(), static_cast<std::size_t>(audio.size())))) {
        startCooldown(base);
        if (error) *error = QStringLiteral("局域网语音服务返回的不是 WAV 音频");
        return false;
    }

    QDir().mkpath(current.cacheDir);
    QSaveFile file(wavPath);
    if (!file.open(QIODevice::WriteOnly) ||
        file.write(audio) != audio.size() || !file.commit()) {
        if (error) *error = QStringLiteral("无法写入语音缓存");
        return false;
    }

    QMutexLocker locker(&mutex_);
    cooldownUntil_ = QDateTime();
    cooldownBase_.clear();
    return true;
}

bool SpeechService::probeGateway(QString* summary, QString* error) const {
    const SpeechConfig current = config();
    const std::string normalized =
        ywd::platform::normalizeGatewayBaseUrl(toStd(current.gatewayBaseUrl));
    if (normalized.empty()) {
        if (error) *error = QStringLiteral("请先填写局域网语音网关地址");
        return false;
    }
    const QString base = QString::fromStdString(normalized);

    int status = 0;
    QString netError;
    const QByteArray health = syncHttp(QUrl(base + QStringLiteral("/health")),
                                       QByteArrayLiteral("GET"), {}, kProbeTimeoutMs,
                                       &status, &netError);
    if (health.isEmpty()) {
        if (error) {
            *error = netError.isEmpty() ? QStringLiteral("无法连接局域网语音服务")
                                        : netError;
        }
        return false;
    }
    if (status != 200) {
        if (error) *error = QStringLiteral("服务返回 HTTP %1").arg(status);
        return false;
    }
    const QJsonObject healthObject = QJsonDocument::fromJson(health).object();
    QStringList engines;
    for (const QJsonValue& value :
         healthObject.value(QStringLiteral("engines")).toArray()) {
        if (value.isString()) {
            engines << value.toString();
        } else if (value.isObject()) {
            const QJsonObject object = value.toObject();
            const QString id = object.value(QStringLiteral("id")).toString();
            if (!id.isEmpty()) engines << id;
        }
    }
    if (engines.isEmpty()) {
        const QString single = healthObject.value(QStringLiteral("engine")).toString();
        if (!single.isEmpty()) engines << single;
    }

    QString result = QStringLiteral("服务正常 · 可用引擎：%1")
                         .arg(engines.isEmpty() ? QStringLiteral("未知")
                                                : engines.join(QStringLiteral("/")));

    const QByteArray voices = syncHttp(QUrl(base + QStringLiteral("/voices")),
                                       QByteArrayLiteral("GET"), {}, kProbeTimeoutMs,
                                       &status, &netError);
    if (!voices.isEmpty() && status == 200) {
        const QJsonArray array =
            QJsonDocument::fromJson(voices).object().value(QStringLiteral("voices")).toArray();
        if (!array.isEmpty()) {
            result += QStringLiteral(" · 可用音色 %1 个").arg(array.size());
        }
    }
    if (summary) *summary = result;
    return true;
}

QString SpeechService::synthesizeLocal(const QString& word,
                                       const SpeechConfig& config,
                                       const QString& wavPath, QString* error) const {
    QDir().mkpath(config.cacheDir);

#if defined(Q_OS_MACOS)
    const QString aiffPath = QFileInfo(wavPath).absolutePath() + QLatin1Char('/') +
                             QFileInfo(wavPath).completeBaseName() + QStringLiteral(".aiff");
    const QString spoken =
        QStringLiteral("[[pbas %1]] %2。").arg(config.pitch).arg(word);
    auto runSay = [&](const QStringList& args) {
        QProcess say;
        say.start(QStringLiteral("/usr/bin/say"), args);
        if (!say.waitForFinished(30000)) {
            say.kill();
            say.waitForFinished(2000);
            return false;
        }
        return say.exitStatus() == QProcess::NormalExit && say.exitCode() == 0;
    };

    bool ok = runSay({QStringLiteral("-v"), QStringLiteral("Tingting"),
                      QStringLiteral("-r"), QString::number(config.rate),
                      QStringLiteral("-o"), aiffPath, spoken});
    if (!ok) {
        ok = runSay({QStringLiteral("-v"), QStringLiteral("Tingting"),
                     QStringLiteral("-r"), QString::number(config.rate),
                     QStringLiteral("-o"), aiffPath, word + QStringLiteral("。")});
    }
    if (!ok) {
        ok = runSay({QStringLiteral("-r"), QString::number(config.rate),
                     QStringLiteral("-o"), aiffPath, word + QStringLiteral("。")});
    }
    if (!ok) {
        if (error) *error = QStringLiteral("本机语音合成失败");
        return {};
    }

    QProcess convert;
    convert.start(QStringLiteral("/usr/bin/afconvert"),
                  {QStringLiteral("-f"), QStringLiteral("WAVE"),
                   QStringLiteral("-d"), QStringLiteral("LEI16@22050"), aiffPath,
                   wavPath});
    if (!convert.waitForFinished(30000)) {
        convert.kill();
        convert.waitForFinished(2000);
    }
    QFile::remove(aiffPath);
    if (!QFile::exists(wavPath)) {
        if (error) {
            *error = QString::fromUtf8(convert.readAllStandardError()).trimmed();
            if (error->isEmpty()) *error = QStringLiteral("音频转换失败");
        }
        return {};
    }
    return wavPath;
#elif defined(Q_OS_WIN)
    // Windows SAPI fallback (task #124 will refine voice/pitch selection).
    const int sapiRate =
        std::clamp(static_cast<int>(std::lround((config.rate - 145) / 12.0)), -10, 10);
    const QString nativePath = QDir::toNativeSeparators(wavPath);
    const QString script =
        QStringLiteral(
            "$ErrorActionPreference='Stop';"
            "Add-Type -AssemblyName System.Speech;"
            "$s=New-Object System.Speech.Synthesis.SpeechSynthesizer;"
            "$s.Rate=%1;"
            "$s.SetOutputToWaveFile('%2');"
            "$s.Speak('%3');"
            "$s.Dispose()")
            .arg(sapiRate)
            .arg(shellQuotePowerShell(nativePath))
            .arg(shellQuotePowerShell(word + QStringLiteral("。")));
    QByteArray encoded;
    encoded.reserve(script.size() * 2);
    for (const QChar ch : script) {
        const ushort value = ch.unicode();
        encoded.append(static_cast<char>(value & 0xFF));
        encoded.append(static_cast<char>((value >> 8) & 0xFF));
    }

    QProcess powershell;
    powershell.start(QStringLiteral("powershell.exe"),
                     {QStringLiteral("-NoProfile"), QStringLiteral("-NonInteractive"),
                      QStringLiteral("-ExecutionPolicy"), QStringLiteral("Bypass"),
                      QStringLiteral("-EncodedCommand"),
                      QString::fromLatin1(encoded.toBase64())});
    if (!powershell.waitForFinished(30000)) {
        powershell.kill();
        powershell.waitForFinished(2000);
    }
    if (powershell.exitStatus() != QProcess::NormalExit ||
        powershell.exitCode() != 0 || !QFile::exists(wavPath)) {
        if (error) {
            *error = QString::fromUtf8(powershell.readAllStandardError()).trimmed();
            if (error->isEmpty()) *error = QStringLiteral("Windows 本机语音合成失败");
        }
        return {};
    }
    return wavPath;
#else
    // Best-effort Linux fallback; not a supported release target yet.
    for (const QString& program :
         {QStringLiteral("espeak-ng"), QStringLiteral("espeak")}) {
        QProcess espeak;
        espeak.start(program, {QStringLiteral("-v"), QStringLiteral("zh"),
                               QStringLiteral("-s"), QString::number(config.rate),
                               QStringLiteral("-w"), wavPath,
                               word + QStringLiteral("。")});
        if (!espeak.waitForFinished(30000)) {
            espeak.kill();
            espeak.waitForFinished(2000);
        }
        if (espeak.exitStatus() == QProcess::NormalExit && espeak.exitCode() == 0 &&
            QFile::exists(wavPath)) {
            return wavPath;
        }
    }
    if (error) *error = QStringLiteral("未找到可用的本机语音引擎");
    return {};
#endif
}

double SpeechService::playFile(const QString& path, QString* error) {
    const SpeechConfig current = config();
    const double duration = wavDurationSeconds(path);
    if (current.muted || path.isEmpty() || !QFile::exists(path)) {
        if (!path.isEmpty() && !QFile::exists(path) && error) {
            *error = QStringLiteral("语音文件不存在");
        }
        return duration > 0.05 ? duration : 0.0;
    }
    output_->setVolume(current.volume);
    player_->stop();
    player_->setSource(QUrl::fromLocalFile(path));
    player_->play();
    return duration > 0.05 ? duration : 0.8;
}

void SpeechService::stop() {
    if (player_) player_->stop();
}

}  // namespace ywd::qt
