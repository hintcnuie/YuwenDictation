#include "Widgets.h"

#include <QFrame>
#include <QLabel>
#include <QPushButton>
#include <QVBoxLayout>
#include <QWidget>

namespace ywd::qt {

QString toQ(const std::string& value) {
    return QString::fromUtf8(value.c_str(), static_cast<int>(value.size()));
}

std::string toStd(const QString& value) {
    const QByteArray utf8 = value.toUtf8();
    return std::string(utf8.constData(), static_cast<std::size_t>(utf8.size()));
}

QString starsText(int stars) {
    if (stars < 0) stars = 0;
    if (stars > 3) stars = 3;
    QString out;
    for (int i = 0; i < 3; ++i) out += (i < stars ? QStringLiteral("★")
                                                  : QStringLiteral("☆"));
    return out;
}

QLabel* makeLabel(const QString& text, const char* objectName,
                  Qt::Alignment alignment) {
    auto* label = new QLabel(text);
    if (objectName) label->setObjectName(QString::fromLatin1(objectName));
    label->setAlignment(alignment);
    label->setTextInteractionFlags(Qt::TextSelectableByMouse);
    return label;
}

QPushButton* makeButton(const QString& text, bool accent, bool soft) {
    auto* button = new QPushButton(text);
    button->setCursor(Qt::PointingHandCursor);
    button->setMinimumHeight(34);
    if (accent) button->setProperty("accent", true);
    if (soft) button->setProperty("soft", true);
    return button;
}

QFrame* makeCard() {
    auto* card = new QFrame;
    card->setObjectName(QStringLiteral("Card"));
    card->setFrameShape(QFrame::NoFrame);
    return card;
}

QLabel* addPageTitle(QWidget* page, const QString& title, const QString& subtitle) {
    auto* layout = qobject_cast<QVBoxLayout*>(page->layout());
    if (!layout) layout = new QVBoxLayout(page);
    layout->setContentsMargins(28, 22, 28, 18);
    layout->setSpacing(8);
    auto* titleLabel = makeLabel(title, "PageTitle");
    layout->addWidget(titleLabel);
    if (!subtitle.isEmpty()) {
        auto* subtitleLabel = makeLabel(subtitle, "Dim");
        subtitleLabel->setWordWrap(true);
        layout->addWidget(subtitleLabel);
    }
    return titleLabel;
}

QWidget* makePage(const QString& title, const QString& subtitle) {
    auto* page = new QWidget;
    page->setObjectName(QStringLiteral("PageArea"));
    new QVBoxLayout(page);
    addPageTitle(page, title, subtitle);
    return page;
}

}  // namespace ywd::qt
