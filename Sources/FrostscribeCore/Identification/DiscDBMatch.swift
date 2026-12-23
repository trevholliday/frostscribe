//
//  DiscDBMatch.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

public struct DiscDBMatch: Equatable, Sendable {

    public var title: String
    public var year: Int
    public var isSeries: Bool
    public var tmdbId: Int?
    public var titles: [Title]

    public var season: Int? {
        titles.lazy.compactMap { if case .episode(let season, _) = $0.kind { season } else { nil } }.first
    }

    // MARK: - Init

    public init(title: String, year: Int, isSeries: Bool, tmdbId: Int?, titles: [Title]) {
        self.title = title
        self.year = year
        self.isSeries = isSeries
        self.tmdbId = tmdbId
        self.titles = titles
    }
}

// MARK: - Child Types

extension DiscDBMatch {
    public enum Kind: Equatable, Sendable {
        case episode(season: Int, episode: Int)
        case feature
        case playAll
        case extra
    }

    public struct Title: Equatable, Sendable {
        public var index: Int
        public var durationSeconds: Int
        public var sizeBytes: Int
        public var sourceFile: String?
        public var kind: Kind
        public var name: String?

        public init(index: Int, durationSeconds: Int, sizeBytes: Int, sourceFile: String?, kind: Kind, name: String?) {
            self.index = index
            self.durationSeconds = durationSeconds
            self.sizeBytes = sizeBytes
            self.sourceFile = sourceFile
            self.kind = kind
            self.name = name
        }
    }
}
