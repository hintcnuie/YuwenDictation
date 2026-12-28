#include "BookRepository.h"

#include <unordered_map>

#include "Json.h"
#include "Paths.h"

namespace ywd::platform {
namespace {

WordMeta parseMeta(const JsonValue& value) {
    WordMeta meta;
    if (const JsonValue* word = value.find("word")) meta.word = word->asString();
    if (const JsonValue* difficulty = value.find("difficulty")) {
        meta.difficulty = difficulty->asString();
    }
    if (const JsonValue* risk = value.find("risk")) meta.risk = risk->asString();
    if (const JsonValue* analysis = value.find("analysis")) {
        meta.analysis = analysis->asString();
    }
    if (const JsonValue* explanation = value.find("explanation")) {
        meta.explanation = explanation->asString();
    }
    if (const JsonValue* types = value.find("error_types")) {
        for (const JsonValue& type : types->asArray()) {
            if (type.isString()) meta.errorTypes.push_back(type.asString());
        }
    }
    return meta;
}

std::string readWord(const JsonValue& value) {
    if (value.isString()) return value.asString();
    if (value.isObject()) {
        if (const JsonValue* word = value.find("word")) return word->asString();
    }
    return {};
}

bool readJsonFile(const std::filesystem::path& path, JsonValue& out,
                  std::string* error) {
    std::string text;
    std::string readError;
    if (!readTextFile(path, &text, &readError)) {
        if (error) *error = readError;
        return false;
    }
    std::string parseError;
    auto parsed = JsonValue::parse(text, &parseError);
    if (!parsed) {
        if (error) *error = path.string() + "：" + parseError;
        return false;
    }
    if (!parsed->isObject()) {
        if (error) *error = path.string() + "：根节点不是 JSON 对象";
        return false;
    }
    out = std::move(*parsed);
    return true;
}

}  // namespace

bool loadWordBook(const std::filesystem::path& dataDir, WordBook& out,
                  std::string* error) {
    if (dataDir.empty()) {
        if (error) *error = "数据目录为空";
        return false;
    }

    const std::filesystem::path basePath =
        dataDir / utf8Path(std::string("小学语文词语表.json"));
    const std::filesystem::path metaPath =
        dataDir / utf8Path(std::string("小学语文词语表_易错频次分析.json"));

    JsonValue baseRoot;
    if (!readJsonFile(basePath, baseRoot, error)) return false;

    std::unordered_map<std::string, WordMeta> metaMap;
    std::string grade;
    JsonValue metaRoot;
    if (readJsonFile(metaPath, metaRoot, nullptr)) {
        if (const JsonValue* g = metaRoot.find("grade")) grade = g->asString();
        if (const JsonValue* units = metaRoot.find("units")) {
            for (const JsonValue& unit : units->asArray()) {
                const JsonValue* sections = unit.find("sections");
                if (!sections) continue;
                for (const JsonValue& section : sections->asArray()) {
                    const JsonValue* words = section.find("words");
                    if (!words) continue;
                    for (const JsonValue& word : words->asArray()) {
                        if (!word.isObject()) continue;
                        WordMeta meta = parseMeta(word);
                        if (!meta.word.empty()) {
                            metaMap[meta.word] = std::move(meta);
                        }
                    }
                }
            }
        }
    }

    WordBook book;
    if (const JsonValue* title = baseRoot.find("title")) book.title = title->asString();
    book.grade = grade;

    const JsonValue* units = baseRoot.find("units");
    if (!units || !units->isArray()) {
        if (error) *error = "主词语表缺少 units";
        return false;
    }

    for (const JsonValue& unitValue : units->asArray()) {
        if (!unitValue.isObject()) continue;
        Unit unit;
        if (const JsonValue* number = unitValue.find("unit")) {
            unit.unit = static_cast<int>(number->asInt());
        }
        if (const JsonValue* name = unitValue.find("unit_name")) {
            unit.name = name->asString();
        }

        if (const JsonValue* sections = unitValue.find("sections")) {
            for (const JsonValue& sectionValue : sections->asArray()) {
                if (!sectionValue.isObject()) continue;
                Section section;
                if (const JsonValue* label = sectionValue.find("label")) {
                    section.label = label->asString();
                }
                if (const JsonValue* title = sectionValue.find("title")) {
                    section.title = title->asString();
                }
                if (const JsonValue* type = sectionValue.find("type")) {
                    section.type = type->asString();
                }
                if (const JsonValue* lesson = sectionValue.find("lesson_num")) {
                    section.lessonNo = static_cast<int>(lesson->asInt());
                } else if (const JsonValue* lesson = sectionValue.find("lesson_no")) {
                    section.lessonNo = static_cast<int>(lesson->asInt());
                }

                if (const JsonValue* words = sectionValue.find("words")) {
                    for (const JsonValue& wordValue : words->asArray()) {
                        std::string word = readWord(wordValue);
                        if (word.empty()) continue;
                        section.words.push_back(word);
                        const auto it = metaMap.find(word);
                        if (it != metaMap.end()) {
                            section.metas.push_back(it->second);
                        } else {
                            WordMeta meta;
                            meta.word = word;
                            section.metas.push_back(std::move(meta));
                        }
                    }
                }
                unit.sections.push_back(std::move(section));
            }
        }
        book.units.push_back(std::move(unit));
    }

    out = std::move(book);
    return true;
}

bool loadPinyinTable(const std::filesystem::path& dataFile,
                     std::map<std::string, std::string>& out,
                     std::string* error) {
    out.clear();
    JsonValue root;
    if (!readJsonFile(dataFile, root, error)) return false;
    for (const auto& [word, pinyin] : root.asObject()) {
        if (pinyin.isString()) out[word] = pinyin.asString();
    }
    return true;
}

}  // namespace ywd::platform
