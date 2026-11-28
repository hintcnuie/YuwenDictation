#include "MatchEngine.h"

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <limits>

namespace {

std::vector<char32_t> decodeUtf8(const std::string& s) {
    std::vector<char32_t> out;
    out.reserve(s.size());
    std::size_t i = 0;
    while (i < s.size()) {
        unsigned char c = static_cast<unsigned char>(s[i]);
        char32_t cp = 0;
        int len = 0;
        if (c < 0x80) {
            cp = c;
            len = 1;
        } else if ((c >> 5) == 0x06) {
            cp = c & 0x1F;
            len = 2;
        } else if ((c >> 4) == 0x0E) {
            cp = c & 0x0F;
            len = 3;
        } else if ((c >> 3) == 0x1E) {
            cp = c & 0x07;
            len = 4;
        } else {
            ++i;
            continue;
        }
        if (i + static_cast<std::size_t>(len) > s.size()) {
            break;
        }
        bool ok = true;
        for (int k = 1; k < len; ++k) {
            unsigned char cc = static_cast<unsigned char>(s[i + static_cast<std::size_t>(k)]);
            if ((cc >> 6) != 0x02) {
                ok = false;
                break;
            }
            cp = (cp << 6) | (cc & 0x3F);
        }
        if (ok) {
            out.push_back(cp);
        }
        i += static_cast<std::size_t>(len);
    }
    return out;
}

void appendUtf8(std::string& out, char32_t cp) {
    if (cp <= 0x7F) {
        out.push_back(static_cast<char>(cp));
    } else if (cp <= 0x7FF) {
        out.push_back(static_cast<char>(0xC0 | ((cp >> 6) & 0x1F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else if (cp <= 0xFFFF) {
        out.push_back(static_cast<char>(0xE0 | ((cp >> 12) & 0x0F)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else {
        out.push_back(static_cast<char>(0xF0 | ((cp >> 18) & 0x07)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    }
}

bool keepCodepoint(char32_t cp) {
    if (cp >= 0x4E00 && cp <= 0x9FFF) return true;  // CJK Unified Ideographs
    if (cp >= 0x3400 && cp <= 0x4DBF) return true;  // CJK Extension A
    if (cp >= 0xF900 && cp <= 0xFAFF) return true;  // CJK Compatibility Ideographs
    if ((cp >= 'A' && cp <= 'Z') || (cp >= 'a' && cp <= 'z')) return true;
    return false;
}

}  // namespace

std::string normalizeForMatch(const std::string& text) {
    const auto cps = decodeUtf8(text);
    std::string out;
    out.reserve(text.size());
    for (char32_t cp : cps) {
        if (keepCodepoint(cp)) {
            appendUtf8(out, cp);
        }
    }
    return out;
}

int editDistanceUtf8(const std::string& a, const std::string& b) {
    const auto ca = decodeUtf8(a);
    const auto cb = decodeUtf8(b);
    const std::size_t n = ca.size();
    const std::size_t m = cb.size();
    if (n == 0) return static_cast<int>(m);
    if (m == 0) return static_cast<int>(n);

    std::vector<int> prev(m + 1);
    std::vector<int> cur(m + 1);
    for (std::size_t j = 0; j <= m; ++j) {
        prev[j] = static_cast<int>(j);
    }
    for (std::size_t i = 1; i <= n; ++i) {
        cur[0] = static_cast<int>(i);
        for (std::size_t j = 1; j <= m; ++j) {
            const int cost = (ca[i - 1] == cb[j - 1]) ? 0 : 1;
            cur[j] = std::min({prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost});
        }
        prev.swap(cur);
    }
    return prev[m];
}

double textSimilarity(const std::string& a, const std::string& b) {
    const auto ca = decodeUtf8(a);
    const auto cb = decodeUtf8(b);
    if (ca.empty() && cb.empty()) return 0.0;
    if (ca == cb) return 1.0;
    const int dist = editDistanceUtf8(a, b);
    const int maxLen = static_cast<int>(std::max(ca.size(), cb.size()));
    if (maxLen == 0) return 0.0;
    return std::max(0.0, 1.0 - static_cast<double>(dist) / static_cast<double>(maxLen));
}

std::vector<WordMatch> alignWords(const std::vector<std::string>& expected,
                                  const std::vector<OcrLine>& lines) {
    std::vector<std::string> expNorm;
    expNorm.reserve(expected.size());
    for (const auto& w : expected) {
        expNorm.push_back(normalizeForMatch(w));
    }

    std::vector<OcrLine> usable;
    std::vector<std::string> recNorm;
    usable.reserve(lines.size());
    recNorm.reserve(lines.size());
    for (const auto& line : lines) {
        std::string norm = normalizeForMatch(line.text);
        if (norm.empty()) continue;
        // A single recognized CJK/Latin char is usually a printed number or noise.
        if (norm.size() <= 1) continue;
        usable.push_back(line);
        recNorm.push_back(std::move(norm));
    }

    const int n = static_cast<int>(expNorm.size());
    const int m = static_cast<int>(usable.size());
    std::vector<WordMatch> result;
    result.reserve(expected.size());
    for (const auto& w : expected) {
        WordMatch wm;
        wm.expected = w;
        result.push_back(wm);
    }
    if (n == 0 || m == 0) {
        return result;
    }

    constexpr double kGap = -0.15;
    constexpr double kMinMatch = 0.35;
    std::vector<std::vector<double>> dp(
        static_cast<std::size_t>(n + 1), std::vector<double>(static_cast<std::size_t>(m + 1), 0.0));
    std::vector<std::vector<int>> choice(
        static_cast<std::size_t>(n + 1), std::vector<int>(static_cast<std::size_t>(m + 1), 0));
    // choice: 0 = match, 1 = skip expected (up), 2 = skip recognized (left)

    for (int i = 1; i <= n; ++i) {
        dp[static_cast<std::size_t>(i)][0] = dp[static_cast<std::size_t>(i - 1)][0] + kGap;
        choice[static_cast<std::size_t>(i)][0] = 1;
    }
    for (int j = 1; j <= m; ++j) {
        dp[0][static_cast<std::size_t>(j)] = dp[0][static_cast<std::size_t>(j - 1)] + kGap;
        choice[0][static_cast<std::size_t>(j)] = 2;
    }

    for (int i = 1; i <= n; ++i) {
        for (int j = 1; j <= m; ++j) {
            const double sim = textSimilarity(expNorm[static_cast<std::size_t>(i - 1)],
                                              recNorm[static_cast<std::size_t>(j - 1)]);
            const double matchScore = (sim >= kMinMatch) ? sim : -0.35;
            const double diag = dp[static_cast<std::size_t>(i - 1)][static_cast<std::size_t>(j - 1)] + matchScore;
            const double up = dp[static_cast<std::size_t>(i - 1)][static_cast<std::size_t>(j)] + kGap;
            const double left = dp[static_cast<std::size_t>(i)][static_cast<std::size_t>(j - 1)] + kGap;

            double best = diag;
            int ch = 0;
            if (up > best + 1e-9) {
                best = up;
                ch = 1;
            }
            if (left > best + 1e-9) {
                best = left;
                ch = 2;
            }
            dp[static_cast<std::size_t>(i)][static_cast<std::size_t>(j)] = best;
            choice[static_cast<std::size_t>(i)][static_cast<std::size_t>(j)] = ch;
        }
    }

    std::vector<int> assignment(static_cast<std::size_t>(n), -1);
    int i = n;
    int j = m;
    while (i > 0 && j > 0) {
        const int ch = choice[static_cast<std::size_t>(i)][static_cast<std::size_t>(j)];
        if (ch == 0) {
            assignment[static_cast<std::size_t>(i - 1)] = j - 1;
            --i;
            --j;
        } else if (ch == 1) {
            --i;
        } else {
            --j;
        }
    }

    for (int k = 0; k < n; ++k) {
        WordMatch& wm = result[static_cast<std::size_t>(k)];
        const int idx = assignment[static_cast<std::size_t>(k)];
        if (idx < 0 || idx >= m) {
            wm.status = MatchStatus::Unclear;
            continue;
        }
        const auto& line = usable[static_cast<std::size_t>(idx)];
        wm.recognized = line.text;
        wm.confidence = line.confidence;
        wm.similarity = textSimilarity(expNorm[static_cast<std::size_t>(k)],
                                       recNorm[static_cast<std::size_t>(idx)]);
        if (wm.confidence < 0.2f) {
            wm.status = MatchStatus::Unclear;
        } else if (wm.similarity >= 0.999) {
            wm.status = MatchStatus::Correct;
        } else if (wm.similarity >= 0.4) {
            wm.status = MatchStatus::Wrong;
        } else {
            wm.status = MatchStatus::Unclear;
        }
    }
    return result;
}

int maxCombo(const std::vector<MatchStatus>& statuses) {
    int best = 0;
    int cur = 0;
    for (auto s : statuses) {
        if (s == MatchStatus::Correct) {
            ++cur;
            best = std::max(best, cur);
        } else {
            cur = 0;
        }
    }
    return best;
}
