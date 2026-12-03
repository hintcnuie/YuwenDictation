#include "AppTheme.h"

#include <QApplication>
#include <QFont>
#include <QPalette>
#include <QStyleFactory>

namespace ywd::qt {
namespace {

QString buildStyleSheet() {
    return QStringLiteral(R"(
QWidget {
    color: #14304A;
    font-size: 14px;
}
QMainWindow, QWidget#Root {
    background: qlineargradient(x1:0, y1:0, x2:0, y2:1,
                                stop:0 #F7FDFF, stop:0.55 #E3F0FD, stop:1 #D2E6FA);
}
QFrame#Header {
    background: #D7EAFF;
    border-bottom: 1px solid #BEDDF9;
}
QWidget#PageArea, QScrollArea#PageScroll {
    background: transparent;
    border: none;
}
QScrollArea > QWidget > QWidget {
    background: transparent;
}
QFrame#Card {
    background: #FFFFFF;
    border: 1px solid #BEDDF9;
    border-radius: 14px;
}
QLabel#AppTitle { font-size: 20px; font-weight: 700; color: #14304A; }
QLabel#PageTitle { font-size: 24px; font-weight: 700; color: #14304A; }
QLabel#SectionTitle { font-size: 18px; font-weight: 700; color: #1477D2; }
QLabel#Dim { color: #557694; font-size: 13px; }
QLabel#Stats { color: #C77B05; font-family: Menlo, Consolas, "Courier New";
               font-size: 14px; font-weight: 600; }
QLabel#Pinyin { color: #1477D2; font-size: 56px; font-weight: 800; }
QLabel#Status { font-size: 15px; font-weight: 600; color: #14304A; }
QLabel#Stars { color: #C77B05; font-size: 52px; font-weight: 800; }
QLabel#MascotBubble {
    background: rgba(255, 255, 255, 0.96);
    border: 1px solid #BEDDF9;
    border-radius: 14px;
    padding: 8px 16px;
    font-size: 13px;
    font-weight: 600;
}
QLabel#Error { color: #C63C35; font-weight: 600; }
QPushButton {
    background: #FFFFFF;
    border: 1px solid #BEDDF9;
    border-radius: 8px;
    padding: 6px 14px;
    font-weight: 600;
    color: #14304A;
}
QPushButton:hover { background: #EEF7FF; }
QPushButton:pressed { background: #DCEFFF; }
QPushButton:disabled { color: #9BB2C6; background: #F4F8FC; border-color: #DCE9F5; }
QPushButton[accent="true"] {
    background: #1477D2;
    border-color: #1477D2;
    color: #FFFFFF;
}
QPushButton[accent="true"]:hover { background: #0F66B8; }
QPushButton[accent="true"]:pressed { background: #0B5AA3; }
QPushButton[soft="true"] { background: #E3F0FD; border-color: #BEDDF9; }
QCheckBox { spacing: 6px; }
QLineEdit, QSpinBox, QDoubleSpinBox, QComboBox {
    background: #FFFFFF;
    border: 1px solid #BEDDF9;
    border-radius: 6px;
    padding: 4px 8px;
    min-height: 22px;
    selection-background-color: #1477D2;
}
QComboBox::drop-down { border: none; width: 18px; }
QSpinBox::up-button, QSpinBox::down-button,
QDoubleSpinBox::up-button, QDoubleSpinBox::down-button { width: 14px; }
QSlider::groove:horizontal { height: 6px; background: #DCEBF9; border-radius: 3px; }
QSlider::sub-page:horizontal { background: #1477D2; border-radius: 3px; }
QSlider::handle:horizontal {
    background: #FFFFFF;
    border: 2px solid #1477D2;
    width: 14px;
    margin: -5px 0;
    border-radius: 8px;
}
QPlainTextEdit#Code {
    background: #F3F9FF;
    border: 1px solid #BEDDF9;
    border-radius: 12px;
    padding: 14px;
    font-family: Menlo, Consolas, "Courier New";
    font-size: 13px;
}
QTableWidget {
    background: #FFFFFF;
    alternate-background-color: #F6FBFF;
    border: 1px solid #BEDDF9;
    border-radius: 10px;
    gridline-color: #E3EEF9;
    selection-background-color: #D6E9FC;
    selection-color: #14304A;
}
QHeaderView::section {
    background: #EAF4FE;
    color: #14304A;
    border: none;
    border-bottom: 1px solid #BEDDF9;
    padding: 6px;
    font-weight: 600;
}
QProgressBar {
    background: #E3F0FD;
    border: 1px solid #BEDDF9;
    border-radius: 6px;
    height: 12px;
    text-align: center;
}
QProgressBar::chunk { background: #1477D2; border-radius: 5px; }
QGroupBox {
    background: #FFFFFF;
    border: 1px solid #BEDDF9;
    border-radius: 12px;
    margin-top: 16px;
    padding: 16px 14px 12px 14px;
    font-weight: 700;
}
QGroupBox::title {
    subcontrol-origin: margin;
    left: 14px;
    padding: 0 6px;
    color: #1477D2;
}
QScrollBar:vertical {
    background: transparent;
    width: 10px;
    margin: 2px;
}
QScrollBar::handle:vertical {
    background: #BEDDF9;
    border-radius: 5px;
    min-height: 30px;
}
QScrollBar::add-line:vertical, QScrollBar::sub-line:vertical { height: 0; }
QToolTip {
    background: #FFFFFF;
    color: #14304A;
    border: 1px solid #BEDDF9;
    padding: 4px 8px;
}
)");
}

}  // namespace

void applyTheme(QApplication& app) {
    app.setStyle(QStyleFactory::create("Fusion"));

    QPalette palette = app.palette();
    palette.setColor(QPalette::Window, theme::backgroundMid());
    palette.setColor(QPalette::WindowText, theme::text());
    palette.setColor(QPalette::Base, theme::card());
    palette.setColor(QPalette::AlternateBase, theme::codeBackground());
    palette.setColor(QPalette::Text, theme::text());
    palette.setColor(QPalette::Button, theme::card());
    palette.setColor(QPalette::ButtonText, theme::text());
    palette.setColor(QPalette::Highlight, theme::accent());
    palette.setColor(QPalette::HighlightedText, Qt::white);
    palette.setColor(QPalette::ToolTipBase, theme::card());
    palette.setColor(QPalette::ToolTipText, theme::text());
    app.setPalette(palette);

    QFont font = app.font();
#ifdef Q_OS_WIN
    font.setFamily(QStringLiteral("Microsoft YaHei UI"));
#elif defined(Q_OS_MACOS)
    font.setFamily(QStringLiteral("PingFang SC"));
#endif
    font.setPointSize(11);
    app.setFont(font);

    app.setStyleSheet(buildStyleSheet());
}

}  // namespace ywd::qt
