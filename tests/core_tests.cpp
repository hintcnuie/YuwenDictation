#include <cassert>
#include <cmath>
#include <iostream>
#include <string>
#include <vector>

#include "BriefingCode.h"
#include "Leitner.h"
#include "MatchEngine.h"
#include "Models.h"
#include "ScoreRules.h"

namespace {

int failures = 0;

void check(bool cond, const std::string& name) {
    if (!cond) {
        ++failures;
        std::cerr << "FAIL: " << name << "\n";
    } else {
        std::cout << "ok: " << name << "\n";
    }
}

OcrLine line(const std::string& text, float confidence = 0.9f) {
    OcrLine l;
    l.text = text;
    l.confidence = confidence;
    return l;
}

void testNormalize() {
    check(normalizeForMatch("1 奇观。") == "奇观", "normalize strips number/punctuation");
    check(normalizeForMatch("汉字 探险！") == "汉字探险", "normalize strips spaces/punctuation");
    check(normalizeForMatch("   ") == "", "normalize whitespace empty");
}

void testEditDistance() {
    check(editDistanceUtf8("奇观", "奇观") == 0, "edit distance exact");
    check(editDistanceUtf8("奇观", "奇关") == 1, "edit distance one char");
    check(editDistanceUtf8("人山人海", "人山") == 2, "edit distance missing chars");
    check(std::abs(textSimilarity("奇观", "奇关") - 0.5) < 1e-9, "similarity half");
    check(textSimilarity("", "") == 0.0, "similarity empty is zero");
}

void testExactAlignment() {
    std::vector<std::string> expected = {"奇观", "据说", "人山人海"};
    std::vector<OcrLine> lines = {line("1 奇观"), line("据说"), line("人山人海")};
    auto matches = alignWords(expected, lines);
    check(matches.size() == 3, "align exact size");
    check(matches[0].status == MatchStatus::Correct, "align exact 0");
    check(matches[1].status == MatchStatus::Correct, "align exact 1");
    check(matches[2].status == MatchStatus::Correct, "align exact 2");
}

void testWrongAlignment() {
    std::vector<std::string> expected = {"奇观", "据说"};
    std::vector<OcrLine> lines = {line("奇关"), line("据说")};
    auto matches = alignWords(expected, lines);
    check(matches[0].status == MatchStatus::Wrong, "align wrong char");
    check(matches[0].recognized == "奇关", "align wrong recognized");
    check(matches[1].status == MatchStatus::Correct, "align wrong second correct");
}

void testNoiseAndSkip() {
    std::vector<std::string> expected = {"奇观", "据说", "人山人海"};
    std::vector<OcrLine> lines = {
        line("汉字探险听写纸"),
        line("奇观"),
        line("人山人海"),
    };
    auto matches = alignWords(expected, lines);
    check(matches[0].status == MatchStatus::Correct, "noise: first correct");
    check(matches[1].status == MatchStatus::Unclear, "noise: skipped expected unclear");
    check(matches[2].status == MatchStatus::Correct, "noise: third correct");
}

void testBlankAndLowConfidence() {
    std::vector<std::string> expected = {"奇观", "据说"};
    std::vector<OcrLine> lines = {line("奇观", 0.05f)};
    auto matches = alignWords(expected, lines);
    check(matches[0].status == MatchStatus::Unclear, "low confidence -> unclear");
    check(matches[1].status == MatchStatus::Unclear, "blank -> unclear");
}

void testCombo() {
    std::vector<MatchStatus> statuses = {
        MatchStatus::Correct, MatchStatus::Correct, MatchStatus::Wrong,
        MatchStatus::Correct, MatchStatus::Correct, MatchStatus::Correct,
    };
    check(maxCombo(statuses) == 3, "max combo");
}

void testStars() {
    check(starsFor(10, 10, 0.0) == 3, "stars 100%");
    check(starsFor(8, 10, 0.0) == 2, "stars 80%");
    check(starsFor(7, 10, 0.0) == 1, "stars 70%");
    check(starsFor(8, 10, 0.7) == 3, "stars improvement to 3");
    check(starsFor(0, 0, 0.0) == 0, "stars empty");
}

void testRewards() {
    RoundSummary s;
    s.total = 10;
    s.correct = 10;
    s.wrong = 0;
    s.unclear = 0;
    s.maxCombo = 10;
    auto r = computeReward(s, 0.0, false);
    check(r.stars == 3, "reward stars");
    check(r.combo == 5, "reward combo clamp");
    check(r.xp == 10 * 10 + 10 * 10 + 3 * 20 + 5 * 5, "reward xp");
    check(r.coins == 10 + 3 * 5, "reward coins");

    auto half = computeReward(s, 1.0, true);
    check(half.xp == r.xp / 2, "reward replay xp halved");
    check(half.coins == 0, "reward replay coins zero");
}

void testLeitner() {
    check(intervalForBox(1) == 1, "interval box1");
    check(intervalForBox(2) == 3, "interval box2");
    check(intervalForBox(3) == 7, "interval box3");

    auto good = applyReview(true, 1, 100);
    check(good.box == 2 && good.nextReviewDay == 103, "leitner correct advance");
    auto bad = applyReview(false, 3, 100);
    check(bad.box == 1 && bad.nextReviewDay == 101, "leitner wrong reset");

    WordStat s;
    s.nextReviewDay = 100;
    check(isDue(s, 100), "leitner due today");
    s.nextReviewDay = 101;
    check(!isDue(s, 100), "leitner not due");
}

void testBriefingCode() {
    const std::string code = buildBriefingCode({"奇观", "据说"});
    check(code.find("using namespace std;") != std::string::npos,
          "briefing adds using namespace std");
    check(code.find("std::") == std::string::npos,
          "briefing code has no std:: prefix");
    check(code.find("vector") == std::string::npos,
          "briefing code has no vector");
    check(code.find("string words[]") != std::string::npos,
          "briefing uses a string array");
    check(code.find("\"奇观\"") != std::string::npos,
          "briefing includes the first word");
    check(code.find("int count = 2;") != std::string::npos,
          "briefing count matches words");
    check(code.find("cout << count") != std::string::npos,
          "briefing prints with cout");

    const std::string escaped = buildBriefingCode({"a\"b\\c"});
    check(escaped.find("\"a\\\"b\\\\c\"") != std::string::npos,
          "briefing escapes quotes and backslashes");

    const std::string empty = buildBriefingCode({});
    check(empty.find("string words[] = {") != std::string::npos,
          "briefing handles an empty word list");
    check(empty.find("int count = 0;") != std::string::npos,
          "briefing empty count is zero");
}

void testFocusPriority() {
    WordMeta normal;
    normal.word = "奇观";
    normal.difficulty = "中等";
    normal.risk = "中";
    WordMeta hard;
    hard.word = "霎时";
    hard.difficulty = "较难";
    hard.risk = "高";
    WordMeta riskOnly;
    riskOnly.word = "模糊";
    riskOnly.difficulty = "中等";
    riskOnly.risk = "高";
    WordMeta difficultyOnly;
    difficultyOnly.word = "逐渐";
    difficultyOnly.difficulty = "较难";
    difficultyOnly.risk = "中";

    check(isFocusWordMeta(hard), "focus: 较难+高");
    check(isFocusWordMeta(riskOnly), "focus: risk 高");
    check(isFocusWordMeta(difficultyOnly), "focus: difficulty 较难");
    check(!isFocusWordMeta(normal), "normal word is not focus");

    Section section;
    section.words = {"奇观", "霎时", "据说", "模糊", "逐渐"};
    section.metas = {normal, hard, normal, riskOnly, difficultyOnly};
    check(section.focusWordCount() == std::size_t{3}, "section focus count");
    const std::vector<std::size_t> expected = {1, 3, 4, 0, 2};
    check(section.practiceOrder() == expected,
          "practice order puts focus words first and keeps original order");

    Section shortSection;
    shortSection.words = {"甲", "乙"};
    shortSection.metas = {hard};
    check(shortSection.focusWordCount() == std::size_t{1},
          "missing meta is treated as normal");
    check(shortSection.practiceOrder() == std::vector<std::size_t>({0, 1}),
          "short section order is safe");

    WordBook book;
    Unit unit;
    unit.unit = 1;
    unit.sections.push_back(section);
    book.units.push_back(unit);
    check(book.focusWordCount() == std::size_t{3}, "book focus count");
    check(book.isFocusWord("霎时"), "book isFocusWord true");
    check(!book.isFocusWord("奇观"), "book isFocusWord false");
    check(!book.isFocusWord("不存在"), "book isFocusWord unknown word");

    WordStat normalManyWrong;
    normalManyWrong.wrong = 9;
    WordStat focusFewWrong;
    focusFewWrong.wrong = 1;
    check(reviewBefore(book, "霎时", focusFewWrong, "奇观", normalManyWrong),
          "review puts focus word before normal with more wrong");
    check(!reviewBefore(book, "奇观", normalManyWrong, "霎时", focusFewWrong),
          "review comparator is asymmetric");
    WordStat normalMoreWrong;
    normalMoreWrong.wrong = 5;
    check(reviewBefore(book, "奇观", normalManyWrong, "据说", normalMoreWrong),
          "review sorts normal words by wrong count");
    check(!reviewBefore(book, "据说", normalMoreWrong, "奇观", normalManyWrong),
          "review wrong count ties break consistently");
}

}  // namespace

int main() {
    testNormalize();
    testEditDistance();
    testExactAlignment();
    testWrongAlignment();
    testNoiseAndSkip();
    testBlankAndLowConfidence();
    testCombo();
    testStars();
    testRewards();
    testLeitner();
    testBriefingCode();
    testFocusPriority();
    if (failures != 0) {
        std::cerr << failures << " test(s) failed\n";
        return 1;
    }
    std::cout << "all core tests passed\n";
    return 0;
}
