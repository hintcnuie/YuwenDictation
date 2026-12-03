#pragma once

#include <QString>

#include <string>

#include "Models.h"

class QFrame;
class QLabel;
class QPushButton;
class QWidget;

namespace ywd::qt {

QString toQ(const std::string& value);
std::string toStd(const QString& value);
QString starsText(int stars);

QLabel* makeLabel(const QString& text, const char* objectName = nullptr,
                  Qt::Alignment alignment = Qt::AlignLeft | Qt::AlignVCenter);
QPushButton* makeButton(const QString& text, bool accent = false, bool soft = false);
QFrame* makeCard();

// A horizontally centred page with the standard 1100x696 content width.
QWidget* makePage(const QString& title, const QString& subtitle = QString());
QLabel* addPageTitle(QWidget* page, const QString& title, const QString& subtitle);

}  // namespace ywd::qt
