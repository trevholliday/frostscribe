//
//  DiscIdentification.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation

public struct DiscIdentification: Equatable, Sendable {

    public var title: String
    public var year: String
    public var isTV: Bool
    public var tmdbId: Int?
    public var posterURL: URL?
    public var backdropURL: URL?
    public var season: Int
    public var startEpisode: Int
    public var confidence: Confidence
    public var isNumberingKnown: Bool
    public var discDBMatch: DiscDBMatch?
    public var episodeNames: [Int: String]
    public var label: DiscLabel

    /// Where this disc starts, according to TheDiscDB. Nil when the disc is not catalogued, or the catalog has no episodes for `season`.
    public var catalogStartEpisode: Int? {
        guard let match = discDBMatch, match.season == season else { return nil }
        return match.startEpisode
    }

    // MARK: - Init

    public init(
        title: String,
        year: String,
        isTV: Bool,
        tmdbId: Int? = nil,
        posterURL: URL? = nil,
        backdropURL: URL? = nil,
        season: Int = 1,
        startEpisode: Int = 1,
        confidence: Confidence = .unknown,
        isNumberingKnown: Bool = false,
        discDBMatch: DiscDBMatch? = nil,
        episodeNames: [Int: String] = [:],
        label: DiscLabel = DiscLabel(title: "")
    ) {
        self.title = title
        self.year = year
        self.isTV = isTV
        self.tmdbId = tmdbId
        self.posterURL = posterURL
        self.backdropURL = backdropURL
        self.season = season
        self.startEpisode = startEpisode
        self.confidence = confidence
        self.isNumberingKnown = isNumberingKnown
        self.discDBMatch = discDBMatch
        self.episodeNames = episodeNames
        self.label = label
    }
}

// MARK: - Child Types

extension DiscIdentification {
    public enum Confidence: Equatable, Sendable {
        case exact
        case likely
        case guess
        case unknown
    }
}
