#pragma once

#include <filesystem>
#include <map>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace ywd::platform {

// Minimal UTF-8 JSON DOM used by the portable data/settings/progress layer.
// The macOS app keeps using NSJSONSerialization; this implementation keeps the
// Windows core and Qt app dependency-free and testable on every platform.
class JsonValue {
public:
    enum class Type { Null, Bool, Number, String, Array, Object };

    using Array = std::vector<JsonValue>;
    using Object = std::map<std::string, JsonValue>;

    JsonValue() = default;

    static JsonValue boolean(bool value);
    static JsonValue number(double value);
    static JsonValue integer(long long value);
    static JsonValue string(std::string value);
    static JsonValue array(Array value = {});
    static JsonValue object(Object value = {});

    Type type() const { return type_; }
    bool isNull() const { return type_ == Type::Null; }
    bool isBool() const { return type_ == Type::Bool; }
    bool isNumber() const { return type_ == Type::Number; }
    bool isString() const { return type_ == Type::String; }
    bool isArray() const { return type_ == Type::Array; }
    bool isObject() const { return type_ == Type::Object; }

    bool asBool(bool fallback = false) const;
    double asDouble(double fallback = 0.0) const;
    long long asInt(long long fallback = 0) const;
    const std::string& asString() const;
    const Array& asArray() const;
    const Object& asObject() const;
    Array& asArray();
    Object& asObject();

    bool contains(const std::string& key) const;
    const JsonValue* find(const std::string& key) const;
    const JsonValue* at(std::size_t index) const;
    std::size_t size() const;

    void set(std::string key, JsonValue value);
    void push(JsonValue value);

    // Parses a complete JSON document. On failure returns std::nullopt and, when
    // provided, fills *error with a position-qualified message.
    static std::optional<JsonValue> parse(std::string_view text,
                                          std::string* error = nullptr);

    // indent < 0 produces a compact single-line document.
    std::string dump(int indent = -1) const;

private:
    Type type_ = Type::Null;
    bool bool_ = false;
    double number_ = 0.0;
    std::string string_;
    Array array_;
    Object object_;
};

bool readTextFile(const std::filesystem::path& path, std::string* out,
                  std::string* error = nullptr);
bool writeTextFile(const std::filesystem::path& path, const std::string& text,
                   std::string* error = nullptr);

bool readTextFile(const std::string& path, std::string* out, std::string* error = nullptr);
bool writeTextFile(const std::string& path, const std::string& text,
                   std::string* error = nullptr);

}  // namespace ywd::platform
