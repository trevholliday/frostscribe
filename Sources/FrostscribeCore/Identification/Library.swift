//
//  Library.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation

public struct LibraryCopy: Equatable, Sendable {

    public var url: URL
    public var episode: Int?
    public var info: MediaInfo

    public var resolutionLabel: String {
        guard let height = info.height else { return "unknown quality" }
        return height >= 2000 ? "4K" : "\(height)p"
    }

    // MARK: - Init

    public init(url: URL, episode: Int? = nil, info: MediaInfo) {
        self.url = url
        self.episode = episode
        self.info = info
    }

    public func isWorthReplacing(with discType: DiscType) -> Bool {
        guard let height = info.height else { return false }
        switch discType {
        case .dvd: return height <= 480
        case .bluray: return height < 1080
        case .uhd: return height < 2160
        case .unknown: return false
        }
    }
}

public enum Library {

    static let videoExtensions: Set<String> = ["mkv", "mp4", "m4v", "mov"]

    public static func copies(of id: DiscIdentification, season: Int, config: Config) async -> [LibraryCopy] {
        let folder = id.isTV
            ? PathBuilder.episodePath(show: id.title, year: id.year, season: season, episode: 1,
                                      baseDir: URL(fileURLWithPath: config.tvDir), mediaServer: config.mediaServer)
                .deletingLastPathComponent()
            : PathBuilder.moviePath(title: id.title, year: id.year,
                                    baseDir: URL(fileURLWithPath: config.moviesDir), mediaServer: config.mediaServer)
                .deletingLastPathComponent()
        guard !id.title.isEmpty,
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return [] }

        let prefix = String(format: "S%02dE", season)
        var copies: [LibraryCopy] = []
        for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
        where videoExtensions.contains(file.pathExtension.lowercased()) {
            let name = file.lastPathComponent
            let episode = name.range(of: prefix).flatMap { Int(name[$0.upperBound...].prefix { $0.isNumber }) }
            guard !id.isTV || episode != nil else { continue }
            copies.append(LibraryCopy(url: file, episode: episode, info: await MediaInfo.read(file)))
        }
        return copies
    }

    /// Lowercased names of the bonus features already saved for this movie or season.
    public static func bonusNames(of id: DiscIdentification, season: Int, config: Config) async -> Set<String> {
        let video = id.isTV
            ? PathBuilder.episodePath(show: id.title, year: id.year, season: season, episode: 1,
                                      baseDir: URL(fileURLWithPath: config.tvDir), mediaServer: config.mediaServer)
            : PathBuilder.moviePath(title: id.title, year: id.year,
                                    baseDir: URL(fileURLWithPath: config.moviesDir), mediaServer: config.mediaServer)
        guard !id.title.isEmpty else { return [] }
        let folders = Set(BonusKind.allCases.map {
            PathBuilder.bonusPath(name: "x", kind: $0, beside: video, mediaServer: config.mediaServer).deletingLastPathComponent()
        })
        let files = folders.flatMap {
            (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? []
        }
        return Set(files.filter { videoExtensions.contains($0.pathExtension.lowercased()) }
            .map { $0.deletingPathExtension().lastPathComponent.lowercased() })
    }

    public static func copy(of item: DiscPlan.Item, isTV: Bool, in copies: [LibraryCopy]) -> LibraryCopy? {
        if isTV {
            return item.episode.flatMap { episode in copies.first { $0.episode == episode } }
        }
        let closest = copies.min { gap($0, item) < gap($1, item) }
        if let closest, gap(closest, item) <= 5 { return closest }
        return item.role == .feature ? copies.first : nil
    }

    public static func alignedStart(of episodes: [DiscTitle], in copies: [LibraryCopy]) -> Int? {
        guard !episodes.isEmpty else { return nil }
        let scored = Set(copies.compactMap(\.episode)).map { start in
            let hits = episodes.enumerated().filter { index, title in
                guard let copy = copies.first(where: { $0.episode == start + index }),
                      let seconds = copy.info.durationSeconds else { return false }
                return abs(seconds - title.durationSeconds) <= 2
            }.count
            return (start: start, hits: hits)
        }
        guard let best = scored.max(by: { ($0.hits, -$0.start) < ($1.hits, -$1.start) }),
              best.hits > 0, best.hits * 2 >= episodes.count else { return nil }
        return best.start
    }
}

private extension Library {
    static func gap(_ copy: LibraryCopy, _ item: DiscPlan.Item) -> Int {
        copy.info.durationSeconds.map { abs($0 - item.title.durationSeconds) } ?? .max
    }
}
