#pragma once
#include <string>
// Quote a single Windows command-line argument; preserve trailing backslashes.
inline std::wstring QuoteArgument(const std::wstring& text) {
    std::wstring result = L"\"";
    size_t slashes = 0;
    for (wchar_t character : text) {
        if (character == L'\\') { ++slashes; continue; }
        if (character == L'"') result.append(slashes * 2 + 1, L'\\');
        else result.append(slashes, L'\\');
        slashes = 0;
        result += character;
    }
    result.append(slashes * 2, L'\\');
    result += L'"';
    return result;
}
