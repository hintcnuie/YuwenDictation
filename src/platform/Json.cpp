#include "Json.h"

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>

namespace ywd::platform {
namespace {

constexpr int kMaxDepth = 200;

void escapeJsonString(const std::string& in, std::string& out) {
    out.push_back('"');
    for (unsigned char c : in) {
        switch (c) {
            case '"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[7];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out.push_back(static_cast<char>(c));
                }
        }
    }
    out.push_back('"');
}

void appendUtf8(std::string& out, unsigned int cp) {
    if (cp <= 0x7F) {
        out.push_back(static_cast<char>(cp));
    } else if (cp <= 0x7FF) {
        out.push_back(static_cast<char>(0xC0 | (cp >> 6)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else if (cp <= 0xFFFF) {
        out.push_back(static_cast<char>(0xE0 | (cp >> 12)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    } else {
        out.push_back(static_cast<char>(0xF0 | (cp >> 18)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 12) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | ((cp >> 6) & 0x3F)));
        out.push_back(static_cast<char>(0x80 | (cp & 0x3F)));
    }
}

int hexDigit(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

class Parser {
public:
    Parser(std::string_view text, std::string* error)
        : text_(text), error_(error) {}

    std::optional<JsonValue> run() {
        skipWhitespace();
        JsonValue value;
        if (!parseValue(value, 0)) return std::nullopt;
        skipWhitespace();
        if (pos_ != text_.size()) {
            fail("unexpected trailing characters");
            return std::nullopt;
        }
        return value;
    }

private:
    bool fail(const std::string& message) {
        if (error_) {
            *error_ = message + " at byte " + std::to_string(pos_);
        }
        return false;
    }

    void skipWhitespace() {
        while (pos_ < text_.size()) {
            const char c = text_[pos_];
            if (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
                ++pos_;
            } else {
                break;
            }
        }
    }

    bool consume(char expected) {
        if (pos_ < text_.size() && text_[pos_] == expected) {
            ++pos_;
            return true;
        }
        return false;
    }

    bool parseValue(JsonValue& out, int depth) {
        if (depth > kMaxDepth) return fail("nesting too deep");
        skipWhitespace();
        if (pos_ >= text_.size()) return fail("unexpected end of input");
        const char c = text_[pos_];
        if (c == '{') return parseObject(out, depth);
        if (c == '[') return parseArray(out, depth);
        if (c == '"') {
            std::string value;
            if (!parseString(value)) return false;
            out = JsonValue::string(std::move(value));
            return true;
        }
        if (c == 't') {
            if (text_.substr(pos_, 4) == "true") {
                pos_ += 4;
                out = JsonValue::boolean(true);
                return true;
            }
            return fail("invalid literal");
        }
        if (c == 'f') {
            if (text_.substr(pos_, 5) == "false") {
                pos_ += 5;
                out = JsonValue::boolean(false);
                return true;
            }
            return fail("invalid literal");
        }
        if (c == 'n') {
            if (text_.substr(pos_, 4) == "null") {
                pos_ += 4;
                out = JsonValue();
                return true;
            }
            return fail("invalid literal");
        }
        if (c == '-' || (c >= '0' && c <= '9')) return parseNumber(out);
        return fail("unexpected character");
    }

    bool parseObject(JsonValue& out, int depth) {
        ++pos_;  // '{'
        JsonValue::Object object;
        skipWhitespace();
        if (consume('}')) {
            out = JsonValue::object(std::move(object));
            return true;
        }
        while (true) {
            skipWhitespace();
            std::string key;
            if (!parseString(key)) return false;
            skipWhitespace();
            if (!consume(':')) return fail("expected ':'");
            JsonValue value;
            if (!parseValue(value, depth + 1)) return false;
            object[std::move(key)] = std::move(value);
            skipWhitespace();
            if (consume(',')) continue;
            if (consume('}')) break;
            return fail("expected ',' or '}'");
        }
        out = JsonValue::object(std::move(object));
        return true;
    }

    bool parseArray(JsonValue& out, int depth) {
        ++pos_;  // '['
        JsonValue::Array array;
        skipWhitespace();
        if (consume(']')) {
            out = JsonValue::array(std::move(array));
            return true;
        }
        while (true) {
            JsonValue value;
            if (!parseValue(value, depth + 1)) return false;
            array.push_back(std::move(value));
            skipWhitespace();
            if (consume(',')) continue;
            if (consume(']')) break;
            return fail("expected ',' or ']'");
        }
        out = JsonValue::array(std::move(array));
        return true;
    }

    bool parseString(std::string& out) {
        if (!consume('"')) return fail("expected string");
        out.clear();
        while (pos_ < text_.size()) {
            const unsigned char c = static_cast<unsigned char>(text_[pos_++]);
            if (c == '"') return true;
            if (c == '\\') {
                if (pos_ >= text_.size()) return fail("unterminated escape");
                const char esc = text_[pos_++];
                switch (esc) {
                    case '"': out.push_back('"'); break;
                    case '\\': out.push_back('\\'); break;
                    case '/': out.push_back('/'); break;
                    case 'b': out.push_back('\b'); break;
                    case 'f': out.push_back('\f'); break;
                    case 'n': out.push_back('\n'); break;
                    case 'r': out.push_back('\r'); break;
                    case 't': out.push_back('\t'); break;
                    case 'u': {
                        unsigned int cp = 0;
                        if (!parseHex4(cp)) return false;
                        if (cp >= 0xD800 && cp <= 0xDBFF) {
                            if (pos_ + 1 >= text_.size() || text_[pos_] != '\\' ||
                                text_[pos_ + 1] != 'u') {
                                return fail("unpaired high surrogate");
                            }
                            pos_ += 2;
                            unsigned int low = 0;
                            if (!parseHex4(low)) return false;
                            if (low < 0xDC00 || low > 0xDFFF) {
                                return fail("invalid low surrogate");
                            }
                            cp = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00);
                        } else if (cp >= 0xDC00 && cp <= 0xDFFF) {
                            return fail("unpaired low surrogate");
                        }
                        appendUtf8(out, cp);
                        break;
                    }
                    default:
                        return fail("invalid escape");
                }
                continue;
            }
            if (c < 0x20) return fail("control character in string");
            out.push_back(static_cast<char>(c));
        }
        return fail("unterminated string");
    }

    bool parseHex4(unsigned int& out) {
        if (pos_ + 4 > text_.size()) return fail("truncated \\u escape");
        unsigned int value = 0;
        for (int i = 0; i < 4; ++i) {
            const int digit = hexDigit(text_[pos_ + static_cast<std::size_t>(i)]);
            if (digit < 0) return fail("invalid \\u escape");
            value = (value << 4) | static_cast<unsigned int>(digit);
        }
        pos_ += 4;
        out = value;
        return true;
    }

    bool parseNumber(JsonValue& out) {
        const std::size_t start = pos_;
        if (text_[pos_] == '-') ++pos_;
        if (pos_ >= text_.size()) return fail("truncated number");
        if (text_[pos_] == '0') {
            ++pos_;
        } else if (text_[pos_] >= '1' && text_[pos_] <= '9') {
            while (pos_ < text_.size() && text_[pos_] >= '0' && text_[pos_] <= '9') ++pos_;
        } else {
            return fail("invalid number");
        }
        if (pos_ < text_.size() && text_[pos_] == '.') {
            ++pos_;
            if (pos_ >= text_.size() || text_[pos_] < '0' || text_[pos_] > '9') {
                return fail("invalid fraction");
            }
            while (pos_ < text_.size() && text_[pos_] >= '0' && text_[pos_] <= '9') ++pos_;
        }
        if (pos_ < text_.size() && (text_[pos_] == 'e' || text_[pos_] == 'E')) {
            ++pos_;
            if (pos_ < text_.size() && (text_[pos_] == '+' || text_[pos_] == '-')) ++pos_;
            if (pos_ >= text_.size() || text_[pos_] < '0' || text_[pos_] > '9') {
                return fail("invalid exponent");
            }
            while (pos_ < text_.size() && text_[pos_] >= '0' && text_[pos_] <= '9') ++pos_;
        }
        const std::string token(text_.substr(start, pos_ - start));
        char* end = nullptr;
        const double value = std::strtod(token.c_str(), &end);
        if (!end || *end != '\0') return fail("invalid number");
        out = JsonValue::number(value);
        return true;
    }

    std::string_view text_;
    std::string* error_;
    std::size_t pos_ = 0;
};

void dumpTo(const JsonValue& value, std::string& out, int indent, int level) {
    const auto newline = [&](int depth) {
        out.push_back('\n');
        out.append(static_cast<std::size_t>(depth * indent), ' ');
    };
    switch (value.type()) {
        case JsonValue::Type::Null:
            out += "null";
            return;
        case JsonValue::Type::Bool:
            out += value.asBool() ? "true" : "false";
            return;
        case JsonValue::Type::Number: {
            const double number = value.asDouble();
            if (std::isfinite(number) && std::floor(number) == number &&
                std::fabs(number) < 1e15) {
                char buf[32];
                std::snprintf(buf, sizeof(buf), "%.0f", number);
                out += buf;
            } else if (std::isfinite(number)) {
                char buf[40];
                std::snprintf(buf, sizeof(buf), "%.15g", number);
                out += buf;
            } else {
                out += "null";
            }
            return;
        }
        case JsonValue::Type::String:
            escapeJsonString(value.asString(), out);
            return;
        case JsonValue::Type::Array: {
            const auto& items = value.asArray();
            if (items.empty()) {
                out += "[]";
                return;
            }
            out.push_back('[');
            for (std::size_t i = 0; i < items.size(); ++i) {
                if (i) out.push_back(',');
                if (indent >= 0) newline(level + 1);
                dumpTo(items[i], out, indent, level + 1);
            }
            if (indent >= 0) newline(level);
            out.push_back(']');
            return;
        }
        case JsonValue::Type::Object: {
            const auto& items = value.asObject();
            if (items.empty()) {
                out += "{}";
                return;
            }
            out.push_back('{');
            bool first = true;
            for (const auto& [key, item] : items) {
                if (!first) out.push_back(',');
                first = false;
                if (indent >= 0) newline(level + 1);
                escapeJsonString(key, out);
                out += indent >= 0 ? ": " : ":";
                dumpTo(item, out, indent, level + 1);
            }
            if (indent >= 0) newline(level);
            out.push_back('}');
            return;
        }
    }
}

const JsonValue::Array kEmptyArray;
const JsonValue::Object kEmptyObject;
const std::string kEmptyString;

}  // namespace

JsonValue JsonValue::boolean(bool value) {
    JsonValue out;
    out.type_ = Type::Bool;
    out.bool_ = value;
    return out;
}

JsonValue JsonValue::number(double value) {
    JsonValue out;
    out.type_ = Type::Number;
    out.number_ = value;
    return out;
}

JsonValue JsonValue::integer(long long value) {
    return number(static_cast<double>(value));
}

JsonValue JsonValue::string(std::string value) {
    JsonValue out;
    out.type_ = Type::String;
    out.string_ = std::move(value);
    return out;
}

JsonValue JsonValue::array(Array value) {
    JsonValue out;
    out.type_ = Type::Array;
    out.array_ = std::move(value);
    return out;
}

JsonValue JsonValue::object(Object value) {
    JsonValue out;
    out.type_ = Type::Object;
    out.object_ = std::move(value);
    return out;
}

bool JsonValue::asBool(bool fallback) const {
    return type_ == Type::Bool ? bool_ : fallback;
}

double JsonValue::asDouble(double fallback) const {
    return type_ == Type::Number ? number_ : fallback;
}

long long JsonValue::asInt(long long fallback) const {
    return type_ == Type::Number ? static_cast<long long>(number_) : fallback;
}

const std::string& JsonValue::asString() const {
    return type_ == Type::String ? string_ : kEmptyString;
}

const JsonValue::Array& JsonValue::asArray() const {
    return type_ == Type::Array ? array_ : kEmptyArray;
}

const JsonValue::Object& JsonValue::asObject() const {
    return type_ == Type::Object ? object_ : kEmptyObject;
}

JsonValue::Array& JsonValue::asArray() {
    if (type_ != Type::Array) {
        type_ = Type::Array;
        array_.clear();
    }
    return array_;
}

JsonValue::Object& JsonValue::asObject() {
    if (type_ != Type::Object) {
        type_ = Type::Object;
        object_.clear();
    }
    return object_;
}

bool JsonValue::contains(const std::string& key) const {
    return find(key) != nullptr;
}

const JsonValue* JsonValue::find(const std::string& key) const {
    if (type_ != Type::Object) return nullptr;
    const auto it = object_.find(key);
    return it == object_.end() ? nullptr : &it->second;
}

const JsonValue* JsonValue::at(std::size_t index) const {
    if (type_ != Type::Array || index >= array_.size()) return nullptr;
    return &array_[index];
}

std::size_t JsonValue::size() const {
    if (type_ == Type::Array) return array_.size();
    if (type_ == Type::Object) return object_.size();
    return 0;
}

void JsonValue::set(std::string key, JsonValue value) {
    asObject()[std::move(key)] = std::move(value);
}

void JsonValue::push(JsonValue value) {
    asArray().push_back(std::move(value));
}

std::optional<JsonValue> JsonValue::parse(std::string_view text, std::string* error) {
    return Parser(text, error).run();
}

std::string JsonValue::dump(int indent) const {
    std::string out;
    dumpTo(*this, out, indent, 0);
    return out;
}

bool readTextFile(const std::filesystem::path& path, std::string* out,
                  std::string* error) {
    std::ifstream in(path, std::ios::binary);
    if (!in) {
        if (error) *error = "无法读取文件：" + path.string();
        return false;
    }
    std::ostringstream buffer;
    buffer << in.rdbuf();
    if (out) *out = buffer.str();
    return true;
}

bool writeTextFile(const std::filesystem::path& path, const std::string& text,
                   std::string* error) {
    std::ofstream out(path, std::ios::binary | std::ios::trunc);
    if (!out) {
        if (error) *error = "无法写入文件：" + path.string();
        return false;
    }
    out.write(text.data(), static_cast<std::streamsize>(text.size()));
    if (!out) {
        if (error) *error = "写入文件失败：" + path.string();
        return false;
    }
    return true;
}

bool readTextFile(const std::string& path, std::string* out, std::string* error) {
    return readTextFile(std::filesystem::path(path), out, error);
}

bool writeTextFile(const std::string& path, const std::string& text,
                   std::string* error) {
    return writeTextFile(std::filesystem::path(path), text, error);
}

}  // namespace ywd::platform
