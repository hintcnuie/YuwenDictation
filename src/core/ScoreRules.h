#pragma once

#include <vector>

#include "MatchEngine.h"

struct RoundSummary {
    int total = 0;
    int correct = 0;
    int wrong = 0;
    int unclear = 0;
    int maxCombo = 0;
};

struct Reward {
    int stars = 0;
    int xp = 0;
    int coins = 0;
    int combo = 0;
};

int starsFor(int correct, int total, double previousBestAccuracy);

Reward computeReward(const RoundSummary& summary,
                     double previousBestAccuracy,
                     bool alreadyThreeStars);
