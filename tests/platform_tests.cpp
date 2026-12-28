#include <chrono>
#include <cmath>
#include <cstddef>
#include <filesystem>
#include <iostream>
#include <string>

#include "BookRepository.h"
#include "CacheKeys.h"
#include "Json.h"
#include "Paths.h"
#include "ProgressRepository.h"
#include "SettingsRepository.h"
#include "VoiceProfiles.h"

#ifndef YWD_SOURCE_DIR
#define YWD_SOURCE_DIR "."
#endif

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

std::filesystem::path makeTempDir() {
    const auto stamp = std::chrono::steady_clock::now().time_since_epoch().count();
    const std::filesystem::path dir =
        std::filesystem::temp_directory_path() /
        ("ywd_platform_test_" + std::to_string(stamp));
    std::filesystem::create_directories(dir);
    return dir;
}

void testJson() {
    std::string error;
    auto parsed = ywd::platform::JsonValue::parse(
        R"({"name":"汉字","count":3,"ratio":0.5,"on":true,"list":[1,"x",null],
            "escaped":"a\nb","surrogate":"😀"})",
        &error);
    check(parsed.has_value(), "json parses object: " + error);
    if (!parsed) return;
    check(parsed->find("name")->asString() == "汉字", "json keeps utf-8 strings");
    check(parsed->find("count")->asInt() == 3, "json integer");
    check(std::fabs(parsed->find("ratio")->asDouble() - 0.5) < 1e-9, "json double");
    check(parsed->find("on")->asBool(), "json bool");
    check(parsed->find("list")->size() == 3, "json array size");
    check(parsed->find("list")->at(1)->asString() == "x", "json array string");
    check(parsed->find("escaped")->asString() == "a\nb", "json escape");
    check(parsed->find("surrogate")->asString() == "\xF0\x9F\x98\x80",
          "json surrogate pair");

    const std::string pretty = parsed->dump(2);
    auto reparsed = ywd::platform::JsonValue::parse(pretty, &error);
    check(reparsed.has_value(), "json dump reparses: " + error);
    check(reparsed && reparsed->find("count")->asInt() == 3, "json roundtrip integer");
    check(reparsed && reparsed->find("name")->asString() == "汉字",
          "json roundtrip utf-8");

    check(!ywd::platform::JsonValue::parse("{bad", &error).has_value(),
          "json rejects invalid document");
    check(!ywd::platform::JsonValue::parse("{} trailing", &error).has_value(),
          "json rejects trailing characters");

    ywd::platform::JsonValue built = ywd::platform::JsonValue::object();
    built.set("a", ywd::platform::JsonValue::integer(1));
    check(built.dump(-1) == R"({"a":1})", "json compact dump");
}

void testCacheKeys() {
    using namespace ywd::platform;
    check(edgeCacheKey("奇观", "xiaoyi", 145, 48) == "6b2c1822727c4886",
          "edge xiaoyi key matches macOS");
    check(edgeCacheKey("奇观", "yunxia", 145, 48) == "087fe8cbcb5f625b",
          "edge yunxia key matches macOS");
    check(edgeCacheKey("奇观", "xiaoxiao", 145, 48) == "2afc698cf4e60add",
          "edge xiaoxiao key matches macOS");
    check(localCacheKey("奇观", 145, 48) == "e77b074ee0fb8068",
          "local key matches macOS");
    check(edgeCacheKey("奇观", "unknown", 145, 48) ==
              edgeCacheKey("奇观", "xiaoyi", 145, 48),
          "unknown profile falls back to xiaoyi");
    check(gatewayCacheKey("奇观", "girl_real", 145, 48) == "09a12079b9765f5d",
          "gateway girl_real key matches macOS");
    check(gatewayCacheKey("奇观", "boy_hero", 145, 48) == "9e7bc3997617e289",
          "gateway boy_hero key matches macOS");
    check(gatewayCacheKey("奇观", "girl_9y", 145, 48) ==
              gatewayCacheKey("奇观", "girl_real", 145, 48),
          "legacy gateway voice migrates");
    check(std::fabs(gatewayDurationFactor(145) - 1.0) < 0.001,
          "duration factor neutral at 145");
    check(std::fabs(gatewayDurationFactor(113) - 1.283) < 0.01,
          "duration factor at 113");
    check(std::fabs(gatewayDurationFactor(220) - 0.659) < 0.01,
          "duration factor at 220");
    check(normalizeGatewayBaseUrl(" 192.168.50.249:8080/ ") ==
              "http://192.168.50.249:8080",
          "gateway base url normalization");
    check(normalizeGatewayBaseUrl("ftp://host").empty(),
          "gateway base url rejects non-http");
    check(looksLikeWav(std::string("RIFF\0\0\0\0WAVE", 12) + std::string(40, '\0')),
          "wav magic detection");
    check(!looksLikeWav("not a wav"), "wav magic rejects text");
}

void testVoiceProfiles() {
    using namespace ywd::platform;
    check(normalizeGatewayVoice("") == "girl_real", "empty gateway voice default");
    check(normalizeGatewayVoice("boy_8y") == "boy_hero", "kokoro boy migration");
    check(normalizeGatewayVoice("narrator_f") == "news_f", "kokoro narrator migration");
    check(gatewayVoiceIds().size() == std::size_t{6}, "six gateway voices");
    check(edgeVoiceName("xiaoyi") == "zh-CN-XiaoyiNeural", "edge xiaoyi voice name");
    check(edgeCacheSegment("yunxia") == "Edge-Yunxia", "edge yunxia segment");
}

void testSettings() {
    using namespace ywd::platform;
    const std::filesystem::path dir = makeTempDir();
    const std::filesystem::path file = dir / "settings.json";

    AppSettings defaults;
    defaults.clampToValidRange();
    check(defaults.speechRate == 145 && defaults.repeats == 2,
          "settings defaults");
    check(defaults.lanTtsBaseURL == "http://192.168.50.249:8080",
          "settings default gateway url");

    AppSettings modified = defaults;
    modified.speechRate = 999;
    modified.pitchBase = 1;
    modified.repeats = 9;
    modified.waitSeconds = 99;
    modified.voiceVolume = -1;
    modified.voiceProfile = "unknown";
    modified.lanTtsVoice = "girl_9y";
    modified.lanTtsBaseURL = " 192.168.50.249:8080/// ";
    modified.ttsProxy = "  http://127.0.0.1:9098  ";

    SettingsRepository store(file);
    std::string error;
    check(store.save(modified, &error), "settings save: " + error);

    const AppSettings loaded = store.load();
    check(loaded.speechRate == 220, "settings clamps speech rate");
    check(loaded.pitchBase == 30, "settings clamps pitch");
    check(loaded.repeats == 3, "settings clamps repeats");
    check(std::fabs(loaded.waitSeconds - 15.0) < 1e-9, "settings clamps wait");
    check(std::fabs(loaded.voiceVolume) < 1e-9, "settings clamps volume");
    check(loaded.voiceProfile == "xiaoyi", "settings normalizes profile");
    check(loaded.lanTtsVoice == "girl_real", "settings migrates gateway voice");
    check(loaded.lanTtsBaseURL == "192.168.50.249:8080",
          "settings trims gateway url");
    check(loaded.ttsProxy == "http://127.0.0.1:9098", "settings trims proxy");

    ywd::platform::writeTextFile(file, "{broken", nullptr);
    const AppSettings fallback = store.load();
    check(fallback.speechRate == 145 && fallback.voiceProfile == "xiaoyi",
          "settings corrupt file falls back to defaults");

    std::filesystem::remove_all(dir);
}

void testProgress() {
    using namespace ywd::platform;
    const std::filesystem::path dir = makeTempDir();
    const std::filesystem::path file = dir / "progress.json";

    GameProfile profile;
    profile.xp = 42;
    profile.coins = 7;
    profile.stars["1-0"] = 3;
    profile.bestAccuracy["1-0"] = 0.87;
    WordStat stat;
    stat.attempts = 3;
    stat.correct = 2;
    stat.wrong = 1;
    stat.box = 2;
    stat.nextReviewDay = 100;
    profile.words["奇观"] = stat;
    SessionRecord record;
    record.levelId = "1-0";
    record.date = "2026-11-30";
    record.total = 3;
    record.correct = 2;
    record.wrong = 1;
    record.unclear = 0;
    record.stars = 2;
    profile.sessions.push_back(record);

    ProgressRepository store(file);
    std::string error;
    check(store.save(profile, &error), "progress save: " + error);
    const GameProfile loaded = store.load();
    check(loaded.xp == 42 && loaded.coins == 7, "progress xp/coins round-trip");
    check(loaded.stars.at("1-0") == 3, "progress stars round-trip");
    check(std::fabs(loaded.bestAccuracy.at("1-0") - 0.87) < 1e-9,
          "progress accuracy round-trip");
    check(loaded.words.at("奇观").wrong == 1 && loaded.words.at("奇观").box == 2,
          "progress word stats round-trip");
    check(loaded.sessions.size() == std::size_t{1} &&
              loaded.sessions[0].levelId == "1-0",
          "progress sessions round-trip");

    ywd::platform::writeTextFile(file, "not json", nullptr);
    check(store.load().xp == 0, "progress corrupt file falls back to empty");

    std::filesystem::remove_all(dir);
}

void testWordBook() {
    using namespace ywd::platform;
    const std::filesystem::path dataDir =
        ywd::platform::utf8Path(YWD_SOURCE_DIR) / "data";

    WordBook book;
    std::string error;
    check(loadWordBook(dataDir, book, &error), "word book loads: " + error);
    check(book.units.size() == std::size_t{8}, "word book has 8 units");
    std::size_t sections = 0;
    for (const Unit& unit : book.units) sections += unit.sections.size();
    check(sections == std::size_t{21}, "word book has 21 sections");
    check(book.wordCount() == std::size_t{220}, "word book has 220 words");
    check(book.title == "小学语文词语表", "word book title");
    check(!book.grade.empty(), "word book grade metadata");

    const WordMeta* meta = book.metaFor("奇观");
    check(meta != nullptr && !meta->analysis.empty(), "word meta for 奇观");
    check(book.units[0].sections[0].lessonNo == 1, "lesson_num parsed");
    check(book.units[0].sections[0].title == "观潮", "section title parsed");
    check(book.units[0].sections[0].displayLabel() == "第1课：观潮",
          "lesson display label includes title");
    const Section& yuandi = book.units[1].sections[3];
    check(yuandi.title.empty(), "yuandi has no title");
    check(yuandi.displayLabel() == yuandi.label, "yuandi display label unchanged");
    check(book.units[0].sections[0].words.size() ==
              book.units[0].sections[0].metas.size(),
          "section words/metas stay parallel");
    check(book.focusWordCount() == std::size_t{22},
          "word book has 22 focus words from difficulty/risk");
    check(book.isFocusWord("霎时") && !book.isFocusWord("奇观"),
          "focus word lookup uses error analysis");
    check(book.metaFor("陵墓") != nullptr && book.metaFor("陵寝") == nullptr,
          "word book matches teacher sheet 陵墓");
    const auto firstOrder = book.units[0].sections[0].practiceOrder();
    check(!firstOrder.empty() &&
              book.units[0].sections[0].words[firstOrder[0]] == "霎时",
          "lesson 1 practices focus word 霎时 first");

    // 老师拼音卷第5-6页：第21/24/25课词序
    auto findLesson = [&](int lessonNo) -> const Section* {
        for (const Unit& unit : book.units) {
            for (const Section& sec : unit.sections) {
                if (sec.lessonNo == lessonNo) return &sec;
            }
        }
        return nullptr;
    };
    if (const Section* l21 = findLesson(21)) {
        check(l21->words.size() == 13, "lesson 21 has 13 words");
        check(l21->words[5] == "充分" && l21->words[10] == "通情达理",
              "lesson 21 follows teacher sheet order");
    } else {
        check(false, "lesson 21 found");
    }
    if (const Section* l24 = findLesson(24)) {
        check(l24->words.size() == 12 && l24->words.back() == "运动员",
              "lesson 24 ends with 运动员");
    } else {
        check(false, "lesson 24 found");
    }
    if (const Section* l25 = findLesson(25)) {
        check(l25->words.size() == 14 && l25->words.back() == "若有所思",
              "lesson 25 ends with 若有所思");
    } else {
        check(false, "lesson 25 found");
    }

    std::map<std::string, std::string> pinyin;
    const std::filesystem::path pinyinFile = dataDir / "pinyin.json";
    check(loadPinyinTable(pinyinFile, pinyin, &error),
          "pinyin table loads: " + error);
    check(pinyin["奇观"] == "qí guān", "pinyin 奇观 matches macOS");
    check(!pinyin["霎时"].empty() && pinyin["霎时"].rfind("sh", 0) == 0,
          "pinyin 霎时 starts with sh");
    check(pinyin.size() >= std::size_t{220}, "pinyin table covers the word book");
    // 拼音卷第5-6页订正：轻声、多音字与易错读音
    check(pinyin["拳头"] == "quán tóu", "pinyin 拳头 quán tóu");
    check(pinyin["鞋子"] == "xié zi", "pinyin 鞋子 neutral zi");
    check(pinyin["胳膊"] == "gē bo", "pinyin 胳膊 neutral bo");
    check(pinyin["角色"] == "jué sè", "pinyin 角色 jué sè");
    check(pinyin["主意"] == "zhǔ yi", "pinyin 主意 neutral yi");
    check(pinyin["充分"] == "chōng fèn", "pinyin 充分 chōng fèn");
    check(pinyin["芋头"] == "yù tou", "pinyin 芋头 neutral tou");
    check(pinyin["干脆"] == "gān cuì", "pinyin 干脆 gān cuì");
    check(pinyin["惩处"] == "chéng chǔ", "pinyin 惩处 chéng chǔ");

    const std::filesystem::path missing = dataDir / "missing.json";
    check(!loadPinyinTable(missing, pinyin, &error) && pinyin.empty(),
          "missing pinyin table is not fatal but returns false");
}

}  // namespace

int main() {
    testJson();
    testCacheKeys();
    testVoiceProfiles();
    testSettings();
    testProgress();
    testWordBook();

    if (failures == 0) {
        std::cout << "All platform tests passed.\n";
        return 0;
    }
    std::cerr << failures << " platform test(s) failed.\n";
    return 1;
}
