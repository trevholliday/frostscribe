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
        disc = Self.extract(#"(?:\b|(?<=\d))(?:DISC|DISK|DVD|BD|D) ?0*(\d{1,2})\b"#, from: &text)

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

    static func extract(_ pattern: String, from text: inout String) -> Int? {
        let regex = try! NSRegularExpression(pattern: pattern)
        guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let full = Range(match.range, in: text),
              let number = Range(match.range(at: 1), in: text),
              let value = Int(text[number]) else { return nil }
        text.replaceSubrange(full, with: " ")
        return value
    }
}
