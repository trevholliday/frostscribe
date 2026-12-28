//
//  DiscPlan.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

public struct DiscPlan: Equatable, Sendable {

    public var items: [Item]
    public var source: Source

    public var wanted: [Item] { items.filter { $0.role == .episode || $0.role == .feature } }

    // MARK: - Init

    public init(items: [Item], source: Source) {
        self.items = items
        self.source = source
    }
}

// MARK: - Child Types

extension DiscPlan {
    public enum Role: String, Equatable, Sendable {
        case episode
        case feature
        case alternate
        case playAll
        case duplicate
        case extra
    }

    public enum Source: Equatable, Sendable {
        case discDB
        case rules
    }

    public struct Item: Equatable, Identifiable, Sendable {
        public var title: DiscTitle
        public var role: Role
        public var season: Int?
        public var episode: Int?
        public var name: String?
        /// Set when the title should be saved as a bonus feature instead of an episode or movie.
        public var bonus: BonusKind?

        public var id: Int { title.number }

        public init(title: DiscTitle, role: Role, season: Int? = nil, episode: Int? = nil, name: String? = nil,
                    bonus: BonusKind? = nil) {
            self.title = title
            self.role = role
            self.season = season
            self.episode = episode
            self.name = name
            self.bonus = bonus
        }
    }
}
