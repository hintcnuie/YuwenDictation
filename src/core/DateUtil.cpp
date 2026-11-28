#include "DateUtil.h"

#include <ctime>

int todayDayNumber() {
    const std::time_t now = std::time(nullptr);
    return static_cast<int>(now / (60 * 60 * 24));
}

std::string todayIsoDate() {
    const std::time_t now = std::time(nullptr);
    std::tm tm{};
#if defined(_WIN32)
    localtime_s(&tm, &now);
#else
    localtime_r(&now, &tm);
#endif
    char buf[16];
    std::strftime(buf, sizeof(buf), "%Y-%m-%d", &tm);
    return std::string(buf);
}
