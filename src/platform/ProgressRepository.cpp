#include "ProgressRepository.h"

#include "Json.h"
#include "Paths.h"

namespace ywd::platform {
namespace {

int readInt(const JsonValue& object, const char* key, int fallback = 0) {
    const JsonValue* value = object.find(key);
    return value && value->isNumber() ? static_cast<int>(value->asInt()) : fallback;
}

}  // namespace

ProgressRepository::ProgressRepository(std::filesystem::path filePath)
    : path_(std::move(filePath)) {
    if (path_.has_parent_path()) ensureDirectory(path_.parent_path());
}

GameProfile ProgressRepository::load() const {
    GameProfile profile;
    std::string text;
    if (!readTextFile(path_, &text, nullptr)) return profile;
    auto parsed = JsonValue::parse(text, nullptr);
    if (!parsed || !parsed->isObject()) return profile;
    const JsonValue& root = *parsed;

    profile.xp = readInt(root, "xp");
    profile.coins = readInt(root, "coins");

    if (const JsonValue* stars = root.find("stars")) {
        for (const auto& [key, value] : stars->asObject()) {
            if (value.isNumber()) profile.stars[key] = static_cast<int>(value.asInt());
        }
    }

    if (const JsonValue* best = root.find("bestAccuracy")) {
        for (const auto& [key, value] : best->asObject()) {
            if (value.isNumber()) profile.bestAccuracy[key] = value.asDouble();
        }
    }

    if (const JsonValue* words = root.find("words")) {
        for (const auto& [key, value] : words->asObject()) {
            if (!value.isObject()) continue;
            WordStat stat;
            stat.attempts = readInt(value, "attempts");
            stat.correct = readInt(value, "correct");
            stat.wrong = readInt(value, "wrong");
            stat.box = readInt(value, "box", 1);
            stat.nextReviewDay = readInt(value, "nextReviewDay");
            profile.words[key] = stat;
        }
    }

    if (const JsonValue* sessions = root.find("sessions")) {
        for (const JsonValue& value : sessions->asArray()) {
            if (!value.isObject()) continue;
            SessionRecord record;
            if (const JsonValue* level = value.find("levelId")) {
                record.levelId = level->asString();
            }
            if (const JsonValue* date = value.find("date")) {
                record.date = date->asString();
            }
            record.total = readInt(value, "total");
            record.correct = readInt(value, "correct");
            record.wrong = readInt(value, "wrong");
            record.unclear = readInt(value, "unclear");
            record.stars = readInt(value, "stars");
            profile.sessions.push_back(std::move(record));
        }
    }
    return profile;
}

bool ProgressRepository::save(const GameProfile& profile, std::string* error) const {
    JsonValue root = JsonValue::object();
    root.set("version", JsonValue::integer(1));
    root.set("xp", JsonValue::integer(profile.xp));
    root.set("coins", JsonValue::integer(profile.coins));

    JsonValue stars = JsonValue::object();
    for (const auto& [key, value] : profile.stars) {
        stars.set(key, JsonValue::integer(value));
    }
    root.set("stars", std::move(stars));

    JsonValue best = JsonValue::object();
    for (const auto& [key, value] : profile.bestAccuracy) {
        best.set(key, JsonValue::number(value));
    }
    root.set("bestAccuracy", std::move(best));

    JsonValue words = JsonValue::object();
    for (const auto& [key, value] : profile.words) {
        JsonValue stat = JsonValue::object();
        stat.set("attempts", JsonValue::integer(value.attempts));
        stat.set("correct", JsonValue::integer(value.correct));
        stat.set("wrong", JsonValue::integer(value.wrong));
        stat.set("box", JsonValue::integer(value.box));
        stat.set("nextReviewDay", JsonValue::integer(value.nextReviewDay));
        words.set(key, std::move(stat));
    }
    root.set("words", std::move(words));

    JsonValue sessions = JsonValue::array();
    for (const SessionRecord& record : profile.sessions) {
        JsonValue item = JsonValue::object();
        item.set("levelId", JsonValue::string(record.levelId));
        item.set("date", JsonValue::string(record.date));
        item.set("total", JsonValue::integer(record.total));
        item.set("correct", JsonValue::integer(record.correct));
        item.set("wrong", JsonValue::integer(record.wrong));
        item.set("unclear", JsonValue::integer(record.unclear));
        item.set("stars", JsonValue::integer(record.stars));
        sessions.push(std::move(item));
    }
    root.set("sessions", std::move(sessions));

    return writeTextFile(path_, root.dump(2) + "\n", error);
}

}  // namespace ywd::platform
