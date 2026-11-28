#pragma once

#include <string>
#include <vector>

enum class MatchStatus {
    Correct = 0,
    Wrong = 1,
    Unclear = 2,
};

struct OcrLine {
    std::string text;
    float confidence = 0.0f;
    // Normalized page coordinates, origin bottom-left (Vision convention).
    double x = 0.0;
    double y = 0.0;
    double w = 0.0;
    double h = 0.0;
};

struct WordMatch {
    std::string expected;
    std::string recognized;
    double similarity = 0.0;
    MatchStatus status = MatchStatus::Unclear;
    float confidence = 0.0f;
};

std::string normalizeForMatch(const std::string& text);

int editDistanceUtf8(const std::string& a, const std::string& b);

double textSimilarity(const std::string& a, const std::string& b);

// Align OCR lines to expected words, preserving order. Noise lines are skipped.
std::vector<WordMatch> alignWords(const std::vector<std::string>& expected,
                                  const std::vector<OcrLine>& lines);

int maxCombo(const std::vector<MatchStatus>& statuses);
