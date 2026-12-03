#!/usr/bin/env swift
// Generates data/pinyin.json from the primary word book.
//
// macOS-only developer tool: it uses Foundation's offline Mandarin-Latin
// transform (the same CFStringTransform the AppKit app uses). The generated
// JSON is committed so Windows/Linux builds need no pinyin dependency.
//
// Usage:
//   swift scripts/gen_pinyin.swift data/小学语文词语表.json data/pinyin.json

import Foundation

func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

let args = CommandLine.arguments
guard args.count == 3 else {
    fail("usage: swift scripts/gen_pinyin.swift <wordbook.json> <pinyin.json>")
}

let inputURL = URL(fileURLWithPath: args[1])
let outputURL = URL(fileURLWithPath: args[2])

guard let data = try? Data(contentsOf: inputURL),
      let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let units = root["units"] as? [[String: Any]] else {
    fail("cannot read word book: \(inputURL.path)")
}

var words = Set<String>()
for unit in units {
    guard let sections = unit["sections"] as? [[String: Any]] else { continue }
    for section in sections {
        guard let items = section["words"] as? [Any] else { continue }
        for item in items {
            if let word = item as? String, !word.isEmpty {
                words.insert(word)
            } else if let entry = item as? [String: Any],
                      let word = entry["word"] as? String, !word.isEmpty {
                words.insert(word)
            }
        }
    }
}

guard !words.isEmpty else { fail("no words found in \(inputURL.path)") }

var table: [String: String] = [:]
for word in words {
    guard let pinyin = word.applyingTransform(.mandarinToLatin, reverse: false),
          !pinyin.isEmpty else {
        fail("pinyin transform failed for \(word)")
    }
    table[word] = pinyin
}

let output = try JSONSerialization.data(
    withJSONObject: table,
    options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
try output.write(to: outputURL, options: .atomic)
print("wrote \(table.count) pinyin entries to \(outputURL.path)")
