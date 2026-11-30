#include "BriefingCode.h"

namespace {

std::string escapeCpp(const std::string& s) {
    std::string out;
    out.reserve(s.size() + 4);
    for (char c : s) {
        if (c == '\\' || c == '"') out.push_back('\\');
        out.push_back(c);
    }
    return out;
}

}  // namespace

std::string buildBriefingCode(const std::vector<std::string>& words) {
    std::string code =
        "#include <iostream>\n#include <string>\n\n"
        "using namespace std;\n\n"
        "int main() {\n    string words[] = {\n";
    if (words.empty()) {
        code += "        \"\"\n";
    } else {
        for (std::size_t i = 0; i < words.size(); ++i) {
            code += "        \"" + escapeCpp(words[i]) + "\"";
            if (i + 1 < words.size()) code += ",";
            code += "\n";
        }
    }
    code +=
        "    };\n"
        "    int count = " + std::to_string(words.size()) + ";\n"
        "    cout << count << \" words ready\\n\";\n"
        "    return 0;\n"
        "}\n";
    return code;
}
