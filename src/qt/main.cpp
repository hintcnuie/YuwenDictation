#include <QApplication>
#include <QDebug>
#include <QIcon>
#include <QMessageBox>
#include <QTemporaryDir>

#include <filesystem>
#include <string>

#include "AppTheme.h"
#include "MainWindow.h"
#include "Paths.h"

namespace {

std::filesystem::path qtPath(const QString& value) {
    const QByteArray utf8 = value.toUtf8();
    return ywd::platform::utf8Path(
        std::string(utf8.constData(), static_cast<std::size_t>(utf8.size())));
}

QString pathToQ(const std::filesystem::path& path) {
    const auto utf8 = path.u8string();
    return QString::fromUtf8(reinterpret_cast<const char*>(utf8.data()),
                             static_cast<int>(utf8.size()));
}

}  // namespace

int main(int argc, char** argv) {
    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("YuwenDictation"));
    app.setApplicationDisplayName(QStringLiteral("汉字探险"));
    app.setOrganizationName(QStringLiteral("hintcnuie"));
    ywd::qt::applyTheme(app);

    const bool smoke = app.arguments().contains(QStringLiteral("--ui-smoke"));

    QTemporaryDir smokeDir;
    ywd::qt::QtAppPaths paths;
    paths.dataDir = ywd::platform::dataDirectory();
    paths.assetsDir = ywd::platform::assetsDirectory();
    paths.imagesDir = ywd::platform::imagesDirectory();
    app.setWindowIcon(QIcon(pathToQ(paths.imagesDir / "logo.png")));
    if (smoke) {
        if (!smokeDir.isValid()) {
            qCritical("Qt UI smoke: cannot create temporary directory");
            return 1;
        }
        paths.supportDir = qtPath(smokeDir.path()) / "support";
    } else {
        paths.supportDir = ywd::platform::appSupportDirectory();
    }

    ywd::qt::MainWindow window(std::move(paths), smoke);
    QString error;
    if (!window.initialize(&error)) {
        if (smoke) {
            qCritical("Qt UI smoke: initialize failed: %s", qPrintable(error));
        } else {
            QMessageBox::critical(&window, QStringLiteral("数据加载失败"), error);
        }
        return 1;
    }

    if (smoke) {
        window.runSmoke();
        return 0;
    }

    window.show();
    return app.exec();
}
