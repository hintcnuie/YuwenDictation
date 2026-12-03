#pragma once

#include <filesystem>
#include <map>
#include <string>

#include "Models.h"

namespace ywd::platform {

// Loads 小学语文词语表.json plus the optional 易错频次分析.json metadata.
// Mirrors src/data/WordBookLoader.mm without depending on Foundation.
bool loadWordBook(const std::filesystem::path& dataDir, WordBook& out,
                  std::string* error = nullptr);

// Loads data/pinyin.json, a flat { "奇观": "qí guān", ... } table generated
// offline on macOS (scripts/gen_pinyin.swift). Missing files are not fatal.
bool loadPinyinTable(const std::filesystem::path& dataFile,
                     std::map<std::string, std::string>& out,
                     std::string* error = nullptr);

}  // namespace ywd::platform
