#include "ScoreRules.h"

#include <algorithm>
#include <cmath>

int starsFor(int correct, int total, double previousBestAccuracy) {
    if (total <= 0) return 0;
    const double accuracy = static_cast<double>(correct) / static_cast<double>(total);
    if (accuracy >= 0.9 - 1e-9) return 3;
    if (previousBestAccuracy > 0.0 &&
        accuracy >= previousBestAccuracy + 0.1 - 1e-9) {
        return 3;
    }
    if (accuracy >= 0.8 - 1e-9) return 2;
    return 1;
}

Reward computeReward(const RoundSummary& summary,
                     double previousBestAccuracy,
                     bool alreadyThreeStars) {
    Reward r;
    r.stars = starsFor(summary.correct, summary.total, previousBestAccuracy);
    r.combo = std::clamp(summary.maxCombo, 0, 5);
    r.xp = summary.total * 10 + summary.correct * 10 + r.stars * 20 + r.combo * 5;
    if (alreadyThreeStars) {
        r.xp /= 2;
        r.coins = 0;
    } else {
        r.coins = 10 + r.stars * 5;
    }
    return r;
}
