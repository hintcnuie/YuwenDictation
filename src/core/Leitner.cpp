#include "Leitner.h"

#include <algorithm>

int intervalForBox(int box) {
    switch (box) {
        case 1: return 1;
        case 2: return 3;
        default: return 7;
    }
}

ReviewUpdate applyReview(bool correct, int currentBox, int todayDay) {
    ReviewUpdate u;
    if (correct) {
        u.box = std::clamp(currentBox + 1, 1, 3);
        u.nextReviewDay = todayDay + intervalForBox(u.box);
    } else {
        u.box = 1;
        u.nextReviewDay = todayDay + 1;
    }
    return u;
}

bool isDue(const WordStat& stat, int todayDay) {
    return stat.nextReviewDay <= todayDay;
}
