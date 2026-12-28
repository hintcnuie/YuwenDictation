#pragma once

#include <map>
#include <string>
#include <vector>

struct WordMeta {
    std::string word;
    std::string difficulty;
    std::string risk;
    std::vector<std::string> errorTypes;
    std::string analysis;
    std::string explanation;
};

struct Section {
    std::string label;
    std::string title;  // 课文标题（如「观潮」），语文园地等为空
    std::string type;  // "lesson" or "yuandi"
    int lessonNo = 0;
    std::vector<std::string> words;
    std::vector<WordMeta> metas;  // parallel to words

    // 界面显示名：有课名时为「第N课：课名」，否则返回原 label。
    std::string displayLabel() const {
        if (!title.empty()) return label + "：" + title;
        return label;
    }
};

struct Unit {
    int unit = 0;
    std::string name;
    std::vector<Section> sections;
};

struct WordBook {
    std::string title;
    std::string grade;
    std::vector<Unit> units;

    std::size_t wordCount() const {
        std::size_t n = 0;
        for (const auto& u : units) {
            for (const auto& s : u.sections) {
                n += s.words.size();
            }
        }
        return n;
    }

    const WordMeta* metaFor(const std::string& word) const {
        for (const auto& u : units) {
            for (const auto& s : u.sections) {
                for (std::size_t i = 0; i < s.words.size(); ++i) {
                    if (s.words[i] == word && i < s.metas.size()) {
                        return &s.metas[i];
                    }
                }
            }
        }
        return nullptr;
    }
};

struct WordStat {
    int attempts = 0;
    int correct = 0;
    int wrong = 0;
    int box = 1;
    int nextReviewDay = 0;
};

struct SessionRecord {
    std::string levelId;
    std::string date;
    int total = 0;
    int correct = 0;
    int wrong = 0;
    int unclear = 0;
    int stars = 0;
};

struct GameProfile {
    int xp = 0;
    int coins = 0;
    std::map<std::string, int> stars;              // levelId -> 0..3
    std::map<std::string, double> bestAccuracy;    // levelId -> 0..1
    std::map<std::string, WordStat> words;         // word -> stats
    std::vector<SessionRecord> sessions;

    int totalStars() const {
        int n = 0;
        for (const auto& [_, s] : stars) {
            n += s;
        }
        return n;
    }
};
