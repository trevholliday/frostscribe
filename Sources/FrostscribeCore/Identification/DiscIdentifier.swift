//
//  DiscIdentifier.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation

public struct DiscIdentifier: Sendable {

    private let tmdb: any TMDBSearching
    private let discDB: TheDiscDBClient
    private let config: Config
    private let queuedJobs: @Sendable () -> [RipQueueJob]

    // MARK: - Init

    public init(
        tmdb: any TMDBSearching,
        config: Config,
        discDB: TheDiscDBClient = TheDiscDBClient(),
        queuedJobs: @escaping @Sendable () -> [RipQueueJob] = { [] }
    ) {
        self.tmdb = tmdb
        self.config = config
        self.discDB = discDB
        self.queuedJobs = queuedJobs
    }

    public func fingerprint() async -> Fingerprint? {
        guard let volume = DiscVolume.mounted() else { return nil }
        let hashes = volume.lookupHashes
        var hash = hashes.first
        var match: DiscDBMatch?
        for candidate in hashes {
            guard let found = try? await discDB.lookup(contentHash: candidate) else { continue }
            hash = candidate
            match = found
            break
        }
        return Fingerprint(volumeName: volume.name, contentHash: hash, metadataTitle: volume.metadataTitle, match: match)
    }

    public func identify(scan: DiscScanResult, fingerprint: Fingerprint?) async -> DiscIdentification {
        let label = DiscLabel(scan.discName ?? fingerprint?.volumeName ?? "")
        var result: DiscIdentification

        if let match = fingerprint?.match {
            result = DiscIdentification(
                title: match.title, year: String(match.year), isTV: match.isSeries, tmdbId: match.tmdbId,
                season: match.season ?? label.season ?? 1, confidence: .exact, isNumberingKnown: true,
                discDBMatch: match, label: label
            )
            let hit = try? await tmdb.searchMulti(query: match.title).first { $0.id == match.tmdbId }
            result.posterURL = hit?.posterURL
            result.backdropURL = hit?.backdropURL
        } else {
            let query = fingerprint?.metadataTitle.map(Self.showName) ?? label.title
            let preferTV = label.season != nil || DiscPlanner.looksLikeTV(scan.titles, discType: scan.discType)
            let results = query.isEmpty ? [] : (try? await tmdb.searchMulti(query: query)) ?? []
            let pick = Self.pick(from: results, query: query, preferTV: preferTV)
            result = DiscIdentification(
                title: pick?.title ?? query,
                year: pick?.year ?? "",
                isTV: preferTV || pick?.mediaType == .tv,
                tmdbId: pick?.id,
                posterURL: pick?.posterURL,
                backdropURL: pick?.backdropURL,
                season: label.season ?? 1,
                confidence: pick.map { Self.normalized($0.title) == Self.normalized(query) ? .likely : .guess } ?? .unknown,
                label: label
            )
        }

        if result.isTV {
            await fillSeason(&result)
        }
        return result
    }

    public func fillSeason(_ result: inout DiscIdentification) async {
        if let tmdbId = result.tmdbId, let episodes = try? await tmdb.episodes(tvId: tmdbId, season: result.season) {
            result.episodeNames = Dictionary(episodes.map { ($0.number, $0.name) }, uniquingKeysWith: { a, _ in a })
        }
        // A catalogued disc keeps its own episode numbers. Continuing after the last ripped file would shift a later disc.
        if let start = result.catalogStartEpisode {
            result.startEpisode = start
            result.isNumberingKnown = true
            return
        }
        let next = Self.nextEpisode(show: result.title, year: result.year, season: result.season,
                                    config: config, jobs: queuedJobs())
        result.startEpisode = result.label.disc == 1 ? 1 : next
        result.isNumberingKnown = result.label.disc == 1 || next > 1
    }

    public static func nextEpisode(show: String, year: String, season: Int, config: Config, jobs: [RipQueueJob]) -> Int {
        let prefix = String(format: "S%02dE", season)
        let folder = PathBuilder.episodePath(
            show: show, year: year, season: season, episode: 1,
            baseDir: URL(fileURLWithPath: config.tvDir), mediaServer: config.mediaServer
        ).deletingLastPathComponent()
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let queued = jobs
            .filter { $0.encodeTitle == show && $0.status != .error && $0.status != .cancelled }
            .compactMap(\.episode)
        let numbers = (files + queued).compactMap { name -> Int? in
            guard let range = name.range(of: prefix) else { return nil }
            return Int(name[range.upperBound...].prefix { $0.isNumber })
        }
        return (numbers.max() ?? 0) + 1
    }
}

// MARK: - Child Types

extension DiscIdentifier {
    public struct Fingerprint: Equatable, Sendable {
        public var volumeName: String
        public var contentHash: String?
        public var metadataTitle: String?
        public var match: DiscDBMatch?

        public init(volumeName: String, contentHash: String?, metadataTitle: String?, match: DiscDBMatch?) {
            self.volumeName = volumeName
            self.contentHash = contentHash
            self.metadataTitle = metadataTitle
            self.match = match
        }
    }
}

// MARK: - Matching

extension DiscIdentifier {
    /// The preferred type wins among equally good titles, but an exact title beats a partial one of the preferred type:
    /// a disc labelled PSYCH is the series, not "Psych: The Movie".
    static func pick(from results: [TMDBClient.SearchResult], query: String, preferTV: Bool) -> TMDBClient.SearchResult? {
        let preferred: TMDBClient.MediaType = preferTV ? .tv : .movie
        let exact = results.filter { normalized($0.title) == normalized(query) }
        return exact.first { $0.mediaType == preferred }
            ?? (preferTV ? nil : exact.first)
            ?? results.first { $0.mediaType == preferred }
            ?? results.first
    }
}

// MARK: - Private

private extension DiscIdentifier {
    static func showName(_ metadataTitle: String) -> String {
        metadataTitle.replacingOccurrences(
            of: #"\s*[:\-–]\s*[^:\-–]*\b(season|series|disc|volume|collection)\b.*$"#,
            with: "", options: [.regularExpression, .caseInsensitive]
        )
    }

    static func normalized(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
