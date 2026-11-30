#pragma once

#include <string>
#include <vector>

// Build the C++ snippet shown on the task briefing page.
// Keep it readable for a primary-school child: no std:: prefixes and no
// vector; a plain string array is used instead.
std::string buildBriefingCode(const std::vector<std::string>& words);
