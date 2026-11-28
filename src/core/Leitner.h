#pragma once

#include "Models.h"

int intervalForBox(int box);

struct ReviewUpdate {
    int box = 1;
    int nextReviewDay = 0;
};

ReviewUpdate applyReview(bool correct, int currentBox, int todayDay);

bool isDue(const WordStat& stat, int todayDay);
