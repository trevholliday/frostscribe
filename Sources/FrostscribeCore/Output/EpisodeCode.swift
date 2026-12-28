//
//  EpisodeCode.swift
//  FrostscribeCore
//

import Foundation

/// S02E13-style codes and the library paths that contain them.
public enum EpisodeCode {
    private static let pattern = #"S(\d{1,2})E(\d{1,3})(?!\d)"#

    public static func formatted(season: Int, episode: Int) -> String {
        String(format: "S%02dE%02d", season, episode)
    }

    public static func parse(_ text: String) -> (season: Int, episode: Int)? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let seasonRange = Range(match.range(at: 1), in: text),
              let episodeRange = Range(match.range(at: 2), in: text),
              let season = Int(text[seasonRange]),
              let episode = Int(text[episodeRange]) else { return nil }
        return (season, episode)
    }

    /// True only when the text is a code and nothing else. A bonus feature's name can mention one.
    public static func isCode(_ text: String?) -> Bool {
        text?.wholeMatch(of: /[Ss]\d{1,2}[Ee]\d{1,3}/) != nil
    }

    /// Point a library path at a different season and episode, keeping the show folder and server layout.
    public static func retargetedPath(_ path: String, season: Int, episode: Int) -> String {
        let file = URL(fileURLWithPath: path)
        let folder = file.deletingLastPathComponent()
        let seasonFolder = folder.lastPathComponent.replacingOccurrences(
            of: #"^(Season ?)\d+$"#, with: "$1" + String(format: "%02d", season), options: .regularExpression
        )
        let name = replacingLastCode(in: file.lastPathComponent, with: formatted(season: season, episode: episode))
        return folder.deletingLastPathComponent().appending(path: seasonFolder).appending(path: name).path
    }

    public static func replacingLastCode(in text: String, with code: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let last = regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).last,
              let range = Range(last.range, in: text) else { return text }
        return text.replacingCharacters(in: range, with: code)
    }
}

public enum RenumberError: LocalizedError, Equatable {
    case notPending
    case episodeTaken(String)

    public var errorDescription: String? {
        switch self {
        case .notPending: "This episode has already started, so its number can't be changed."
        case .episodeTaken(let code): "\(code) is already queued or in your library."
        }
    }

    /// Throws when another waiting job or an existing file already has `path`.
    static func check(_ path: String, replacing current: String, code: String, otherOutputs: [String]) throws {
        guard path != current else { return }
        if otherOutputs.contains(path) || FileManager.default.fileExists(atPath: path) {
            throw RenumberError.episodeTaken(code)
        }
    }
}
