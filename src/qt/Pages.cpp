#include "Pages.h"

#include <QCheckBox>
#include <QColor>
#include <QComboBox>
#include <QFont>
#include <QFormLayout>
#include <QFrame>
#include <QGridLayout>
#include <QGroupBox>
#include <QHBoxLayout>
#include <QHeaderView>
#include <QImage>
#include <QLabel>
#include <QLineEdit>
#include <QPixmap>
#include <QPlainTextEdit>
#include <QProgressBar>
#include <QPushButton>
#include <QScrollArea>
#include <QScrollBar>
#include <QSlider>
#include <QTimer>
#include <QTableWidget>
#include <QTableWidgetItem>
#include <QVBoxLayout>

#include <algorithm>
#include <cmath>

#include "VoiceProfiles.h"
#include "Widgets.h"

namespace ywd::qt {
namespace {

QWidget* sliderRow(QSlider* slider, QLabel* value, QWidget* parent) {
    auto* row = new QWidget(parent);
    auto* layout = new QHBoxLayout(row);
    layout->setContentsMargins(0, 0, 0, 0);
    layout->setSpacing(8);
    layout->addWidget(slider, 1);
    value->setMinimumWidth(42);
    value->setAlignment(Qt::AlignRight | Qt::AlignVCenter);
    layout->addWidget(value);
    return row;
}

QSlider* makeSlider(int minimum, int maximum, int value, QWidget* parent) {
    auto* slider = new QSlider(Qt::Horizontal, parent);
    slider->setRange(minimum, maximum);
    slider->setValue(value);
    slider->setPageStep(1);
    return slider;
}

void setComboData(QComboBox* combo, const QString& data, const QString& label) {
    int index = combo->findData(data);
    if (index < 0) {
        combo->addItem(label, data);
        index = combo->count() - 1;
    }
    combo->setCurrentIndex(index);
}

QString recognizedText(const QString& value) {
    return value.isEmpty() ? QStringLiteral("—") : value;
}

}  // namespace

// ---------------------------------------------------------------- MapPage

MapPage::MapPage(const WordBook& book, const GameProfile& profile,
                 QWidget* parent)
    : QWidget(parent) {
    setObjectName(QStringLiteral("PageArea"));
    auto* root = new QVBoxLayout(this);
    root->setContentsMargins(28, 18, 28, 18);
    root->setSpacing(10);
    root->addWidget(makeLabel(QStringLiteral("选择关卡 · 每写对一个词，就给方块基地充能"),
                              "Dim"));

    auto* scroll = new QScrollArea;
    scroll->setObjectName(QStringLiteral("PageScroll"));
    scroll->setWidgetResizable(true);
    scroll->setFrameShape(QFrame::NoFrame);
    scroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);

    auto* document = new QWidget;
    auto* documentLayout = new QVBoxLayout(document);
    documentLayout->setContentsMargins(0, 0, 0, 0);
    documentLayout->setSpacing(12);

    int flatIndex = 0;
    for (const Unit& unit : book.units) {
        auto* card = makeCard();
        card->setMinimumHeight(132);
        auto* cardLayout = new QVBoxLayout(card);
        cardLayout->setContentsMargins(16, 12, 16, 12);
        cardLayout->setSpacing(8);
        cardLayout->addWidget(makeLabel(toQ(unit.name), "SectionTitle"));

        auto* grid = new QGridLayout;
        grid->setHorizontalSpacing(8);
        grid->setVerticalSpacing(8);
        for (std::size_t s = 0; s < unit.sections.size(); ++s) {
            const Section& section = unit.sections[s];
            const std::string levelId =
                std::to_string(unit.unit) + "-" + std::to_string(s);
            int stars = 0;
            const auto it = profile.stars.find(levelId);
            if (it != profile.stars.end()) stars = it->second;

            auto* button = makeButton(
                QStringLiteral("%1  ·  %2词  %3")
                    .arg(toQ(section.displayLabel()))
                    .arg(section.words.size())
                    .arg(starsText(stars)),
                stars > 0, stars == 0);
            button->setMinimumHeight(42);
            // Without this the first button takes focus and the scroll area
            // auto-scrolls, hiding the first unit's title.
            button->setFocusPolicy(Qt::NoFocus);
            const int index = flatIndex++;
            connect(button, &QPushButton::clicked, this,
                    [this, index] { emit lessonSelected(index); });
            grid->addWidget(button, static_cast<int>(s / 3),
                            static_cast<int>(s % 3));
        }
        for (int column = 0; column < 3; ++column) grid->setColumnStretch(column, 1);
        cardLayout->addLayout(grid);
        documentLayout->addWidget(card);
    }
    documentLayout->addStretch(1);
    scroll->setWidget(document);
    root->addWidget(scroll, 1);

    // Open on the first unit (macOS does the same); the scroll area otherwise
    // auto-reveals the last focused child.
    QTimer::singleShot(0, scroll,
                       [scroll] { scroll->verticalScrollBar()->setValue(0); });
}

// ----------------------------------------------------------- BriefingPage

BriefingPage::BriefingPage(const QString& levelLabel, const QString& unitName,
                           int wordCount, int repeats, const QString& code,
                           QWidget* parent)
    : QWidget(parent) {
    setObjectName(QStringLiteral("PageArea"));
    auto* root = new QVBoxLayout(this);
    root->setContentsMargins(28, 20, 28, 16);
    root->setSpacing(8);
    root->addWidget(makeLabel(QStringLiteral("任务简报 · %1").arg(levelLabel),
                              "PageTitle"));
    root->addWidget(makeLabel(QStringLiteral("%1 · %2 个词语 · 每个词读 %3 遍")
                                  .arg(unitName)
                                  .arg(wordCount)
                                  .arg(repeats),
                              "Dim"));

    auto* codeView = new QPlainTextEdit;
    codeView->setObjectName(QStringLiteral("Code"));
    codeView->setReadOnly(true);
    codeView->setPlainText(code);
    codeView->setLineWrapMode(QPlainTextEdit::NoWrap);
    codeView->setMinimumHeight(300);
    root->addWidget(codeView, 1);

    auto* buttons = new QHBoxLayout;
    buttons->setSpacing(10);
    auto* print = makeButton(QStringLiteral("打印听写纸"));
    print->setEnabled(false);
    print->setToolTip(QStringLiteral("Windows 打印与 PDF 将在 US-2-13 (#128) 接入"));
    connect(print, &QPushButton::clicked, this, &BriefingPage::printRequested);
    buttons->addWidget(print);

    auto* run = makeButton(QStringLiteral("运行（开始听写）"), true);
    run->setMinimumWidth(180);
    connect(run, &QPushButton::clicked, this, &BriefingPage::runRequested);
    buttons->addWidget(run);

    auto* back = makeButton(QStringLiteral("返回词汇表"));
    connect(back, &QPushButton::clicked, this, &BriefingPage::backRequested);
    buttons->addWidget(back);
    buttons->addStretch(1);
    root->addLayout(buttons);
}

// ---------------------------------------------------------- DictationPage

DictationPage::DictationPage(int totalWords, int repeats, QWidget* parent)
    : QWidget(parent) {
    setObjectName(QStringLiteral("PageArea"));
    auto* root = new QVBoxLayout(this);
    root->setContentsMargins(28, 20, 28, 16);
    root->setSpacing(8);

    root->addWidget(makeLabel(QStringLiteral("听写中 · 请准备好纸和笔"), "PageTitle"));
    root->addWidget(makeLabel(
        QStringLiteral("看屏幕中间的拼音写词语 · 每个词读 %1 遍").arg(repeats),
        "Dim"));

    progressLabel_ = makeLabel(QStringLiteral("第 1 个 / 共 %1 个").arg(totalWords),
                               "Stats");
    root->addWidget(progressLabel_);

    progress_ = new QProgressBar;
    progress_->setRange(0, std::max(1, totalWords));
    progress_->setValue(0);
    progress_->setTextVisible(false);
    progress_->setMaximumHeight(12);
    root->addWidget(progress_);

    pinyinLabel_ = makeLabel(QStringLiteral("拼音准备中…"), "Pinyin",
                             Qt::AlignCenter);
    pinyinLabel_->setMinimumHeight(140);
    root->addWidget(pinyinLabel_, 1);

    statusLabel_ = makeLabel(QStringLiteral("正在准备语音…"), "Status");
    statusLabel_->setWordWrap(true);
    root->addWidget(statusLabel_);

    auto* buttons = new QHBoxLayout;
    buttons->setSpacing(10);
    auto* replay = makeButton(QStringLiteral("重播"));
    auto* pause = makeButton(QStringLiteral("暂停"));
    auto* skip = makeButton(QStringLiteral("跳过"));
    auto* finish = makeButton(QStringLiteral("完成听写 → 拍照评分"), true);
    finish->setMinimumWidth(220);
    pauseButton_ = pause;
    controls_ = {replay, pause, skip, finish};
    for (QPushButton* button : controls_) {
        button->setEnabled(false);
        button->setMinimumWidth(110);
        buttons->addWidget(button);
    }
    buttons->addStretch(1);
    root->addLayout(buttons);

    connect(replay, &QPushButton::clicked, this, &DictationPage::replayRequested);
    connect(pause, &QPushButton::clicked, this, &DictationPage::pauseRequested);
    connect(skip, &QPushButton::clicked, this, &DictationPage::skipRequested);
    connect(finish, &QPushButton::clicked, this, &DictationPage::finishRequested);

    auto* note = makeLabel(
        QStringLiteral("屏幕上只显示拼音，不显示汉字答案；听不清可以按“重播”。"),
        "Dim");
    note->setWordWrap(true);
    root->addWidget(note);
}

void DictationPage::setProgress(int index, int total) {
    progressLabel_->setText(
        QStringLiteral("第 %1 个 / 共 %2 个").arg(index).arg(total));
    progress_->setRange(0, std::max(1, total));
    progress_->setValue(index);
}

void DictationPage::setPinyin(const QString& pinyin) {
    pinyinLabel_->setText(pinyin.isEmpty() ? QStringLiteral("…") : pinyin);
}

void DictationPage::setStatus(const QString& status) {
    statusLabel_->setText(status);
}

void DictationPage::setPaused(bool paused) {
    pauseButton_->setText(paused ? QStringLiteral("继续")
                                 : QStringLiteral("暂停"));
}

void DictationPage::setControlsEnabled(bool enabled) {
    for (QPushButton* button : controls_) button->setEnabled(enabled);
}

// -------------------------------------------------------------- PhotoPage

PhotoPage::PhotoPage(const QString& levelLabel,
                     const std::vector<std::string>& words, QWidget* parent)
    : QWidget(parent) {
    setObjectName(QStringLiteral("PageArea"));
    for (const std::string& word : words) {
        expected_.push_back(toQ(word));
        recognized_.push_back(QStringLiteral("—"));
    }

    auto* root = new QVBoxLayout(this);
    root->setContentsMargins(28, 18, 28, 14);
    root->setSpacing(8);
    root->addWidget(makeLabel(QStringLiteral("拍照评分 · %1").arg(levelLabel),
                              "PageTitle"));
    root->addWidget(makeLabel(
        QStringLiteral("拍照/OCR 由 US-2-12 接入；本轮可导入图片或直接手动勾选，"
                       "确认后同样计入成绩。"),
        "Dim"));

    auto* top = new QHBoxLayout;
    top->setSpacing(8);
    auto* camera = makeButton(QStringLiteral("拍照"));
    camera->setEnabled(false);
    camera->setToolTip(QStringLiteral("摄像头拍照将在 US-2-12 (#125) 接入"));
    auto* import = makeButton(QStringLiteral("导入图片"));
    auto* analyze = makeButton(QStringLiteral("开始分析"));
    analyze->setEnabled(false);
    analyze->setToolTip(QStringLiteral("Windows OCR 对齐将在 US-2-12 (#127) 接入"));
    auto* allCorrect = makeButton(QStringLiteral("全部正确"), false, true);
    confirmButton_ = makeButton(QStringLiteral("确认结果 → 结算"), true);
    auto* back = makeButton(QStringLiteral("返回词汇表"));
    top->addWidget(camera);
    top->addWidget(import);
    top->addWidget(analyze);
    top->addStretch(1);
    top->addWidget(allCorrect);
    top->addWidget(confirmButton_);
    top->addWidget(back);
    root->addLayout(top);

    statusLabel_ = makeLabel(QStringLiteral("手动模式：请逐词选择正确 / 错误 / 待确认"),
                             "Status");
    statusLabel_->setWordWrap(true);
    root->addWidget(statusLabel_);

    auto* body = new QHBoxLayout;
    body->setSpacing(14);

    auto* previewCard = makeCard();
    previewCard->setFixedWidth(360);
    auto* previewLayout = new QVBoxLayout(previewCard);
    previewLayout->setContentsMargins(12, 12, 12, 12);
    preview_ = new QLabel(QStringLiteral("尚未选择照片\n可点“导入图片”或直接手动勾选"));
    preview_->setAlignment(Qt::AlignCenter);
    preview_->setWordWrap(true);
    preview_->setMinimumHeight(420);
    preview_->setStyleSheet(
        QStringLiteral("background:#F6FBFF;border:1px dashed #BEDDF9;"
                       "border-radius:10px;color:#557694;"));
    previewLayout->addWidget(preview_, 1);
    body->addWidget(previewCard);

    table_ = new QTableWidget(static_cast<int>(expected_.size()), 4);
    table_->setHorizontalHeaderLabels(
        {QStringLiteral("序号"), QStringLiteral("词语"),
         QStringLiteral("识别结果"), QStringLiteral("判定")});
    table_->verticalHeader()->setVisible(false);
    table_->setEditTriggers(QAbstractItemView::NoEditTriggers);
    table_->setSelectionMode(QAbstractItemView::NoSelection);
    table_->setAlternatingRowColors(true);
    table_->horizontalHeader()->setSectionResizeMode(0, QHeaderView::ResizeToContents);
    table_->horizontalHeader()->setSectionResizeMode(1, QHeaderView::ResizeToContents);
    table_->horizontalHeader()->setSectionResizeMode(2, QHeaderView::Stretch);
    table_->horizontalHeader()->setSectionResizeMode(3, QHeaderView::Fixed);
    table_->setColumnWidth(3, 150);
    for (int row = 0; row < static_cast<int>(expected_.size()); ++row) {
        table_->setRowHeight(row, 42);
        auto* number = new QTableWidgetItem(QString::number(row + 1));
        number->setForeground(QColor("#557694"));
        table_->setItem(row, 0, number);
        auto* word = new QTableWidgetItem(expected_[static_cast<std::size_t>(row)]);
        QFont font = word->font();
        font.setBold(true);
        font.setPointSize(font.pointSize() + 1);
        word->setFont(font);
        table_->setItem(row, 1, word);
        table_->setItem(row, 2,
                        new QTableWidgetItem(
                            recognizedText(recognized_[static_cast<std::size_t>(row)])));
        auto* combo = new QComboBox(table_);
        combo->addItems({QStringLiteral("正确"), QStringLiteral("错误"),
                         QStringLiteral("待确认")});
        combo->setCurrentIndex(2);
        table_->setCellWidget(row, 3, combo);
    }
    body->addWidget(table_, 1);
    root->addLayout(body, 1);

    connect(import, &QPushButton::clicked, this, &PhotoPage::importRequested);
    connect(analyze, &QPushButton::clicked, this, &PhotoPage::analyzeRequested);
    connect(allCorrect, &QPushButton::clicked, this, &PhotoPage::markAllCorrect);
    connect(confirmButton_, &QPushButton::clicked, this,
            &PhotoPage::confirmRequested);
    connect(back, &QPushButton::clicked, this, &PhotoPage::backRequested);
}

void PhotoPage::setStatus(const QString& status) {
    statusLabel_->setText(status);
}

void PhotoPage::setPhoto(const QImage& image, const QString& info) {
    if (!image.isNull()) {
        preview_->setPixmap(QPixmap::fromImage(image).scaled(
            330, 420, Qt::KeepAspectRatio, Qt::SmoothTransformation));
        preview_->setText(QString());
    }
    if (!info.isEmpty()) statusLabel_->setText(info);
}

std::vector<int> PhotoPage::statuses() const {
    std::vector<int> out;
    out.reserve(expected_.size());
    for (int row = 0; row < static_cast<int>(expected_.size()); ++row) {
        int status = 2;
        if (auto* combo = qobject_cast<QComboBox*>(table_->cellWidget(row, 3))) {
            status = combo->currentIndex();
        }
        out.push_back(status);
    }
    return out;
}

int PhotoPage::rowCount() const {
    return static_cast<int>(expected_.size());
}

void PhotoPage::markAllCorrect() {
    for (int row = 0; row < static_cast<int>(expected_.size()); ++row) {
        if (auto* combo = qobject_cast<QComboBox*>(table_->cellWidget(row, 3))) {
            combo->setCurrentIndex(0);
        }
    }
    statusLabel_->setText(QStringLiteral("已全部标记为正确，请确认后结算。"));
}

QString PhotoPage::recognizedAt(int row) const {
    if (row < 0 || row >= static_cast<int>(recognized_.size())) return {};
    return recognized_[static_cast<std::size_t>(row)];
}

// ------------------------------------------------------------- ResultPage

ResultPage::ResultPage(int stars, int xp, int coins, int combo, int correct,
                       int total, const QString& praise,
                       const QString& suggestion, QWidget* parent)
    : QWidget(parent) {
    setObjectName(QStringLiteral("PageArea"));
    auto* root = new QVBoxLayout(this);
    root->setContentsMargins(28, 22, 28, 18);
    root->setSpacing(10);
    root->addWidget(makeLabel(QStringLiteral("任务结算"), "PageTitle"));

    auto* starLabel = makeLabel(starsText(stars), "Stars");
    starLabel->setMinimumHeight(72);
    root->addWidget(starLabel);

    root->addWidget(makeLabel(
        QStringLiteral("+%1 XP    +%2 能量币    最高连击 ×%3    答对 %4 / %5")
            .arg(xp)
            .arg(coins)
            .arg(combo)
            .arg(correct)
            .arg(total),
        "Stats"));

    auto* praiseLabel = makeLabel(praise, "Status");
    praiseLabel->setWordWrap(true);
    QFont praiseFont = praiseLabel->font();
    praiseFont.setPointSize(praiseFont.pointSize() + 3);
    praiseLabel->setFont(praiseFont);
    root->addWidget(praiseLabel);

    auto* suggestionLabel = makeLabel(suggestion, "Dim");
    suggestionLabel->setWordWrap(true);
    QFont suggestionFont = suggestionLabel->font();
    suggestionFont.setPointSize(suggestionFont.pointSize() + 1);
    suggestionLabel->setFont(suggestionFont);
    root->addWidget(suggestionLabel);

    root->addStretch(1);
    auto* buttons = new QHBoxLayout;
    buttons->setSpacing(10);
    auto* next = makeButton(QStringLiteral("下一关"), true);
    auto* retry = makeButton(QStringLiteral("再来一次"));
    auto* errors = makeButton(QStringLiteral("看错词本"));
    auto* map = makeButton(QStringLiteral("回词汇表"));
    buttons->addWidget(next);
    buttons->addWidget(retry);
    buttons->addWidget(errors);
    buttons->addWidget(map);
    buttons->addStretch(1);
    root->addLayout(buttons);
    root->addWidget(makeLabel(QStringLiteral("继续闯关，能量会越来越多！"), "Dim"));

    connect(next, &QPushButton::clicked, this, &ResultPage::nextRequested);
    connect(retry, &QPushButton::clicked, this, &ResultPage::retryRequested);
    connect(errors, &QPushButton::clicked, this, &ResultPage::errorsRequested);
    connect(map, &QPushButton::clicked, this, &ResultPage::mapRequested);
}

// ------------------------------------------------------------- ErrorsPage

ErrorsPage::ErrorsPage(const std::vector<ErrorEntry>& entries, QWidget* parent)
    : QWidget(parent) {
    setObjectName(QStringLiteral("PageArea"));
    auto* root = new QVBoxLayout(this);
    root->setContentsMargins(28, 20, 28, 16);
    root->setSpacing(10);
    root->addWidget(makeLabel(QStringLiteral("错词本"), "PageTitle"));

    if (entries.empty()) {
        root->addWidget(makeLabel(QStringLiteral("还没有错词，先去闯一关吧。"), "Dim"));
        root->addStretch(1);
    } else {
        auto* table = new QTableWidget(static_cast<int>(entries.size()), 4);
        table->setHorizontalHeaderLabels(
            {QStringLiteral("词语"), QStringLiteral("错误次数"),
             QStringLiteral("Box"), QStringLiteral("提示")});
        table->verticalHeader()->setVisible(false);
        table->setEditTriggers(QAbstractItemView::NoEditTriggers);
        table->setSelectionBehavior(QAbstractItemView::SelectRows);
        table->setAlternatingRowColors(true);
        table->horizontalHeader()->setSectionResizeMode(0, QHeaderView::ResizeToContents);
        table->horizontalHeader()->setSectionResizeMode(1, QHeaderView::ResizeToContents);
        table->horizontalHeader()->setSectionResizeMode(2, QHeaderView::ResizeToContents);
        table->horizontalHeader()->setSectionResizeMode(3, QHeaderView::Stretch);
        for (int row = 0; row < static_cast<int>(entries.size()); ++row) {
            const ErrorEntry& entry = entries[static_cast<std::size_t>(row)];
            table->setRowHeight(row, 42);
            auto* word = new QTableWidgetItem(entry.word);
            QFont font = word->font();
            font.setBold(true);
            word->setFont(font);
            table->setItem(row, 0, word);
            table->setItem(row, 1, new QTableWidgetItem(QString::number(entry.wrong)));
            table->setItem(row, 2, new QTableWidgetItem(QString::number(entry.box)));
            table->setItem(row, 3, new QTableWidgetItem(entry.analysis));
        }
        root->addWidget(table, 1);
    }

    auto* buttons = new QHBoxLayout;
    buttons->setSpacing(10);
    auto* review = makeButton(QStringLiteral("开始复习"), true);
    review->setEnabled(!entries.empty());
    auto* back = makeButton(QStringLiteral("回词汇表"));
    buttons->addWidget(review);
    buttons->addWidget(back);
    buttons->addStretch(1);
    root->addLayout(buttons);

    connect(review, &QPushButton::clicked, this, &ErrorsPage::reviewRequested);
    connect(back, &QPushButton::clicked, this, &ErrorsPage::mapRequested);
}

// ----------------------------------------------------------- SettingsPage

SettingsPage::SettingsPage(QWidget* parent) : QWidget(parent) {
    setObjectName(QStringLiteral("PageArea"));
    auto* root = new QVBoxLayout(this);
    root->setContentsMargins(28, 18, 28, 16);
    root->setSpacing(10);
    root->addWidget(makeLabel(QStringLiteral("设置"), "PageTitle"));

    auto* scroll = new QScrollArea;
    scroll->setObjectName(QStringLiteral("PageScroll"));
    scroll->setWidgetResizable(true);
    scroll->setFrameShape(QFrame::NoFrame);
    scroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);

    auto* content = new QWidget;
    auto* columns = new QHBoxLayout(content);
    columns->setContentsMargins(0, 0, 0, 0);
    columns->setSpacing(14);
    auto* left = new QVBoxLayout;
    left->setSpacing(12);
    auto* right = new QVBoxLayout;
    right->setSpacing(12);
    columns->addLayout(left, 1);
    columns->addLayout(right, 1);

    // ---- 听写节奏
    auto* rhythm = new QGroupBox(QStringLiteral("听写节奏"));
    auto* rhythmForm = new QFormLayout(rhythm);
    rhythmForm->setSpacing(8);
    rateSlider_ = makeSlider(100, 220, 145, rhythm);
    rateValue_ = makeLabel(QStringLiteral("145"));
    rhythmForm->addRow(QStringLiteral("语速"), sliderRow(rateSlider_, rateValue_, rhythm));
    pitchSlider_ = makeSlider(30, 80, 48, rhythm);
    pitchValue_ = makeLabel(QStringLiteral("48"));
    rhythmForm->addRow(QStringLiteral("音高"),
                       sliderRow(pitchSlider_, pitchValue_, rhythm));
    auto* pitchNote = makeLabel(
        QStringLiteral("IndexTTS 不支持音高；本机/Edge 语音仍会使用。"), "Dim");
    pitchNote->setWordWrap(true);
    rhythmForm->addRow(pitchNote);
    waitSlider_ = makeSlider(3, 15, 7, rhythm);
    waitValue_ = makeLabel(QStringLiteral("7 秒"));
    rhythmForm->addRow(QStringLiteral("等待"), sliderRow(waitSlider_, waitValue_, rhythm));
    repeatsCombo_ = new QComboBox(rhythm);
    repeatsCombo_->addItem(QStringLiteral("1 遍"), 1);
    repeatsCombo_->addItem(QStringLiteral("2 遍"), 2);
    repeatsCombo_->addItem(QStringLiteral("3 遍"), 3);
    rhythmForm->addRow(QStringLiteral("重复"), repeatsCombo_);
    left->addWidget(rhythm);

    // ---- 声音与专注
    auto* sound = new QGroupBox(QStringLiteral("声音与专注"));
    auto* soundLayout = new QVBoxLayout(sound);
    soundLayout->setSpacing(6);
    voiceEnabled_ = new QCheckBox(QStringLiteral("语音朗读"));
    sfxEnabled_ = new QCheckBox(QStringLiteral("音效"));
    musicEnabled_ = new QCheckBox(QStringLiteral("背景音乐"));
    focusMode_ = new QCheckBox(QStringLiteral("专注模式（隐藏吉祥物与背景音乐）"));
    soundLayout->addWidget(voiceEnabled_);
    soundLayout->addWidget(sfxEnabled_);
    soundLayout->addWidget(musicEnabled_);
    soundLayout->addWidget(focusMode_);
    auto* volumes = new QFormLayout;
    volumes->setSpacing(6);
    voiceVolume_ = makeSlider(0, 100, 100, sound);
    voiceVolumeValue_ = makeLabel(QStringLiteral("100"));
    volumes->addRow(QStringLiteral("语音音量"),
                    sliderRow(voiceVolume_, voiceVolumeValue_, sound));
    bgmVolume_ = makeSlider(0, 100, 16, sound);
    bgmVolumeValue_ = makeLabel(QStringLiteral("16"));
    volumes->addRow(QStringLiteral("音乐音量"),
                    sliderRow(bgmVolume_, bgmVolumeValue_, sound));
    sfxVolume_ = makeSlider(0, 100, 42, sound);
    sfxVolumeValue_ = makeLabel(QStringLiteral("42"));
    volumes->addRow(QStringLiteral("音效音量"),
                    sliderRow(sfxVolume_, sfxVolumeValue_, sound));
    soundLayout->addLayout(volumes);
    left->addWidget(sound);
    left->addStretch(1);

    // ---- 音色与语音源
    auto* voice = new QGroupBox(QStringLiteral("音色与语音源"));
    auto* voiceLayout = new QVBoxLayout(voice);
    voiceLayout->setSpacing(8);
    auto* profileForm = new QFormLayout;
    profileForm->setSpacing(6);
    profileCombo_ = new QComboBox(voice);
    profileCombo_->addItem(QStringLiteral("小艺·女童"), QStringLiteral("xiaoyi"));
    profileCombo_->addItem(QStringLiteral("云夏·男童"), QStringLiteral("yunxia"));
    profileCombo_->addItem(QStringLiteral("晓晓·温柔"), QStringLiteral("xiaoxiao"));
    profileForm->addRow(QStringLiteral("Edge 音色"), profileCombo_);
    voiceLayout->addLayout(profileForm);
    edgeCacheEnabled_ = new QCheckBox(QStringLiteral("使用预生成的 EdgeTTS 语音包"));
    voiceLayout->addWidget(edgeCacheEnabled_);

    gatewayEnabled_ = new QCheckBox(
        QStringLiteral("启用局域网 IndexTTS 网关（仅家庭局域网）"));
    voiceLayout->addWidget(gatewayEnabled_);
    auto* gatewayForm = new QFormLayout;
    gatewayForm->setSpacing(6);
    gatewayUrl_ = new QLineEdit(voice);
    gatewayUrl_->setPlaceholderText(QStringLiteral("http://192.168.50.249:8080"));
    gatewayForm->addRow(QStringLiteral("网关地址"), gatewayUrl_);
    gatewayVoice_ = new QComboBox(voice);
    for (const std::string& id : ywd::platform::gatewayVoiceIds()) {
        gatewayVoice_->addItem(
            toQ(ywd::platform::gatewayVoiceDisplayName(id)), toQ(id));
    }
    gatewayForm->addRow(QStringLiteral("网关音色"), gatewayVoice_);
    voiceLayout->addLayout(gatewayForm);

    auto* gatewayButtons = new QHBoxLayout;
    gatewayButtons->setSpacing(8);
    probeButton_ = makeButton(QStringLiteral("检测服务"));
    previewButton_ = makeButton(QStringLiteral("试听当前音色"), false, true);
    gatewayButtons->addWidget(probeButton_);
    gatewayButtons->addWidget(previewButton_);
    gatewayButtons->addStretch(1);
    voiceLayout->addLayout(gatewayButtons);
    gatewayStatus_ = makeLabel(QStringLiteral("网关关闭时全部使用离线语音包。"), "Dim");
    gatewayStatus_->setWordWrap(true);
    voiceLayout->addWidget(gatewayStatus_);
    previewStatus_ = makeLabel(QString(), "Dim");
    previewStatus_->setWordWrap(true);
    voiceLayout->addWidget(previewStatus_);
    right->addWidget(voice);

    // ---- 数据与维护
    auto* data = new QGroupBox(QStringLiteral("数据与维护"));
    auto* dataLayout = new QVBoxLayout(data);
    dataLayout->setSpacing(8);
    dataPath_ = makeLabel(QStringLiteral("数据目录：—"), "Dim");
    dataPath_->setWordWrap(true);
    dataLayout->addWidget(dataPath_);
    auto* dataButtons = new QGridLayout;
    dataButtons->setHorizontalSpacing(8);
    dataButtons->setVerticalSpacing(8);
    auto* open = makeButton(QStringLiteral("打开数据目录"));
    auto* cleanTts = makeButton(QStringLiteral("清理语音缓存"));
    auto* cleanPhotos = makeButton(QStringLiteral("清理照片"));
    auto* reset = makeButton(QStringLiteral("重置设置"));
    dataButtons->addWidget(open, 0, 0);
    dataButtons->addWidget(cleanTts, 0, 1);
    dataButtons->addWidget(cleanPhotos, 1, 0);
    dataButtons->addWidget(reset, 1, 1);
    dataLayout->addLayout(dataButtons);
    dataStatus_ = makeLabel(QString(), "Dim");
    dataStatus_->setWordWrap(true);
    dataLayout->addWidget(dataStatus_);
    right->addWidget(data);
    right->addStretch(1);

    scroll->setWidget(content);
    root->addWidget(scroll, 1);

    const auto notify = [this] { notifyChanged(); };
    for (QSlider* slider :
         {rateSlider_, pitchSlider_, waitSlider_, voiceVolume_, bgmVolume_,
          sfxVolume_}) {
        connect(slider, &QSlider::valueChanged, this, [this, notify](int) {
            updateValueLabels();
            notify();
        });
    }
    for (QCheckBox* box :
         {voiceEnabled_, sfxEnabled_, musicEnabled_, focusMode_,
          edgeCacheEnabled_, gatewayEnabled_}) {
        connect(box, &QCheckBox::toggled, this, [this, notify](bool) {
            syncGatewayControls();
            notify();
        });
    }
    connect(profileCombo_, &QComboBox::currentIndexChanged, this,
            [notify](int) { notify(); });
    connect(repeatsCombo_, &QComboBox::currentIndexChanged, this,
            [notify](int) { notify(); });
    connect(gatewayVoice_, &QComboBox::currentIndexChanged, this,
            [notify](int) { notify(); });
    connect(gatewayUrl_, &QLineEdit::editingFinished, this, notify);

    connect(probeButton_, &QPushButton::clicked, this,
            &SettingsPage::probeGatewayRequested);
    connect(previewButton_, &QPushButton::clicked, this,
            &SettingsPage::previewVoiceRequested);
    connect(open, &QPushButton::clicked, this,
            &SettingsPage::openDataFolderRequested);
    connect(cleanTts, &QPushButton::clicked, this,
            &SettingsPage::cleanTtsCacheRequested);
    connect(cleanPhotos, &QPushButton::clicked, this,
            &SettingsPage::cleanPhotosRequested);
    connect(reset, &QPushButton::clicked, this,
            &SettingsPage::resetSettingsRequested);

    syncGatewayControls();
}

void SettingsPage::setSettings(const AppSettings& settings) {
    updating_ = true;
    rateSlider_->setValue(settings.speechRate);
    pitchSlider_->setValue(settings.pitchBase);
    waitSlider_->setValue(static_cast<int>(std::lround(settings.waitSeconds)));
    int repeatIndex = repeatsCombo_->findData(settings.repeats);
    if (repeatIndex >= 0) repeatsCombo_->setCurrentIndex(repeatIndex);
    voiceEnabled_->setChecked(settings.voiceEnabled);
    sfxEnabled_->setChecked(settings.sfxEnabled);
    musicEnabled_->setChecked(settings.musicEnabled);
    focusMode_->setChecked(settings.focusMode);
    voiceVolume_->setValue(static_cast<int>(std::lround(settings.voiceVolume * 100)));
    bgmVolume_->setValue(static_cast<int>(std::lround(settings.bgmVolume * 100)));
    sfxVolume_->setValue(static_cast<int>(std::lround(settings.sfxVolume * 100)));
    int profileIndex = profileCombo_->findData(toQ(settings.voiceProfile));
    if (profileIndex >= 0) profileCombo_->setCurrentIndex(profileIndex);
    edgeCacheEnabled_->setChecked(settings.edgeTtsCacheEnabled);
    gatewayEnabled_->setChecked(settings.lanTtsEnabled);
    gatewayUrl_->setText(toQ(settings.lanTtsBaseURL));
    setComboData(gatewayVoice_, toQ(settings.lanTtsVoice),
                 toQ(ywd::platform::gatewayVoiceDisplayName(settings.lanTtsVoice)));
    updateValueLabels();
    syncGatewayControls();
    updating_ = false;
}

AppSettings SettingsPage::collect() const {
    AppSettings settings;
    settings.speechRate = rateSlider_->value();
    settings.pitchBase = pitchSlider_->value();
    settings.waitSeconds = static_cast<double>(waitSlider_->value());
    settings.repeats = repeatsCombo_->currentData().toInt();
    settings.voiceEnabled = voiceEnabled_->isChecked();
    settings.sfxEnabled = sfxEnabled_->isChecked();
    settings.musicEnabled = musicEnabled_->isChecked();
    settings.focusMode = focusMode_->isChecked();
    settings.voiceVolume = voiceVolume_->value() / 100.0;
    settings.bgmVolume = bgmVolume_->value() / 100.0;
    settings.sfxVolume = sfxVolume_->value() / 100.0;
    settings.voiceProfile = toStd(profileCombo_->currentData().toString());
    settings.edgeTtsCacheEnabled = edgeCacheEnabled_->isChecked();
    settings.lanTtsEnabled = gatewayEnabled_->isChecked();
    settings.lanTtsBaseURL = toStd(gatewayUrl_->text().trimmed());
    settings.lanTtsVoice = toStd(gatewayVoice_->currentData().toString());
    settings.theme = "light-blue";
    settings.clampToValidRange();
    return settings;
}

void SettingsPage::setDataPath(const QString& path) {
    dataPath_->setText(QStringLiteral("数据目录：%1").arg(path));
}

void SettingsPage::setGatewayStatus(const QString& status) {
    gatewayStatus_->setText(status);
}

void SettingsPage::setPreviewStatus(const QString& status) {
    previewStatus_->setText(status);
}

void SettingsPage::setDataStatus(const QString& status) {
    dataStatus_->setText(status);
}

void SettingsPage::setBusy(bool busy) {
    probeButton_->setEnabled(!busy);
    previewButton_->setEnabled(!busy);
}

void SettingsPage::updateValueLabels() {
    rateValue_->setText(QString::number(rateSlider_->value()));
    pitchValue_->setText(QString::number(pitchSlider_->value()));
    waitValue_->setText(QStringLiteral("%1 秒").arg(waitSlider_->value()));
    voiceVolumeValue_->setText(QString::number(voiceVolume_->value()));
    bgmVolumeValue_->setText(QString::number(bgmVolume_->value()));
    sfxVolumeValue_->setText(QString::number(sfxVolume_->value()));
}

void SettingsPage::notifyChanged() {
    if (!updating_) emit settingsChanged();
}

void SettingsPage::syncGatewayControls() {
    const bool enabled = gatewayEnabled_->isChecked();
    gatewayUrl_->setEnabled(enabled);
    gatewayVoice_->setEnabled(enabled);
    probeButton_->setEnabled(enabled);
    previewButton_->setEnabled(true);
}

}  // namespace ywd::qt
