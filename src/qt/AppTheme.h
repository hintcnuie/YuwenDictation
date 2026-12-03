#pragma once

#include <QColor>

class QApplication;

namespace ywd::qt {

// Light-blue tech theme from docs/08-UI与听写体验升级.md.
namespace theme {
inline QColor backgroundTop() { return QColor("#F7FDFF"); }
inline QColor backgroundMid() { return QColor("#E3F0FD"); }
inline QColor backgroundBottom() { return QColor("#D2E6FA"); }
inline QColor header() { return QColor("#D7EAFF"); }
inline QColor headerDeep() { return QColor("#BEDDF9"); }
inline QColor card() { return QColor("#FFFFFF"); }
inline QColor text() { return QColor("#14304A"); }
inline QColor dim() { return QColor("#557694"); }
inline QColor accent() { return QColor("#1477D2"); }
inline QColor accentSoft() { return QColor("#D6E9FC"); }
inline QColor yellow() { return QColor("#C77B05"); }
inline QColor red() { return QColor("#C63C35"); }
inline QColor border() { return QColor("#BEDDF9"); }
inline QColor codeBackground() { return QColor("#F3F9FF"); }
}  // namespace theme

void applyTheme(QApplication& app);

}  // namespace ywd::qt
