//
//  DiscLabel.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation

public struct DiscLabel: Equatable, Sendable {

    public var title: String
    public var season: Int?
    public var disc: Int?

    // MARK: - Init

    public init(title: String, season: Int? = nil, disc: Int? = nil) {
        self.title = title
        self.season = season
        self.disc = disc
    }

    public init(_ raw: String) {
        var text = raw.uppercased()
            .replacingOccurrences(of: #"[_.\-:]+"#, with: " ", options: .regularExpression)

        season = Self.extract(#"\b(?:SEASON|SERIES|S) ?0*(\d{1,2})(?=\b|D)"#, from: &text)
            ?? Self.extractWord(#"\b(?:SEASON|SERIES) (\#(Self.numberWordPattern))\b"#, from: &text)
        disc = Self.extract(#"(?:\b|(?<=\d))(?:DISC|DISK|DVD|BD|D) ?0*(\d{1,2})\b"#, from: &text)
            ?? Self.extractWord(#"\b(?:DISC|DISK) (\#(Self.numberWordPattern))\b"#, from: &text)

        let words = text.split(separator: " ").filter { !Self.noise.contains(String($0)) }
        title = words.joined(separator: " ").capitalized
    }
}

// MARK: - Private

private extension DiscLabel {
    static let noise: Set<String> = [
        "BLURAY", "BLU", "RAY", "DVD", "DISC", "DISK", "BD", "UHD", "HDR", "4K", "REMUX",
        "WS", "FS", "WIDESCREEN", "FULLSCREEN", "16X9", "SKU", "NTSC", "PAL",
    ]

    /// English spellings of 1...30, hyphenated forms stored with spaces ("TWENTY ONE").
    static let numberWords: [String: Int] = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        var words: [String: Int] = [:]
        for value in 1...30 {
            guard let spelled = formatter.string(from: NSNumber(value: value)) else { continue }
            let word = spelled.uppercased()
                .replacingOccurrences(of: #"[_.\-:]+"#, with: " ", options: .regularExpression)
            words[word] = value
        }
        return words
    }()

    static let numberWordPattern: String = numberWords.keys
        .sorted { $0.count > $1.count }
        .map { NSRegularExpression.escapedPattern(for: $0).replacingOccurrences(of: " ", with: " +") }
        .joined(separator: "|")

    static func extract(_ pattern: String, from text: inout String) -> Int? {
        let regex = try! NSRegularExpression(pattern: pattern)
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let full = Range(match.range, in: text),
              let number = Range(match.range(at: 1), in: text),
              let value = Int(text[number]) else { return nil }
        text.replaceSubrange(full, with: " ")
        return value
    }

    static func extractWord(_ pattern: String, from text: inout String) -> Int? {
        let regex = try! NSRegularExpression(pattern: pattern)
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let full = Range(match.range, in: text),
              let number = Range(match.range(at: 1), in: text) else { return nil }
        let word = text[number].split(separator: " ").joined(separator: " ")
        guard let value = numberWords[word] else { return nil }
        text.replaceSubrange(full, with: " ")
        return value
    }
}
