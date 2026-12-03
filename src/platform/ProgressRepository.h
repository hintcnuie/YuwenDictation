#pragma once

#include <filesystem>
#include <string>

#include "Models.h"

namespace ywd::platform {

// Portable counterpart of src/services/ProgressStore.mm. The JSON schema is
// identical (version/xp/coins/stars/bestAccuracy/words/sessions).
class ProgressRepository {
public:
    explicit ProgressRepository(std::filesystem::path filePath);

    const std::filesystem::path& path() const { return path_; }

    GameProfile load() const;
    bool save(const GameProfile& profile, std::string* error = nullptr) const;

private:
    std::filesystem::path path_;
};

}  // namespace ywd::platform
