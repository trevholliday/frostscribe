//
//  DiscPlanner.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation

public enum DiscPlanner {

    static let minimumSeconds = 300
    static let episodeTolerance = 0.15
    static let longFactor = 1.6
    static let featuretteSeconds = 15 * 60

    public static func plan(
        titles: [DiscTitle],
        discType: DiscType,
        isTV: Bool,
        season: Int,
        startEpisode: Int,
        match: DiscDBMatch? = nil
    ) -> DiscPlan {
        if let match, let plan = plan(titles: titles, match: match, isTV: isTV) {
            return markingBonuses(in: plan, isTV: isTV)
        }
        let items = isTV
            ? tvItems(titles, discType: discType, season: season, startEpisode: startEpisode)
            : movieItems(titles, discType: discType)
        return markingBonuses(in: DiscPlan(items: items, source: .rules), isTV: isTV)
    }

    public static func looksLikeTV(_ titles: [DiscTitle], discType: DiscType) -> Bool {
        let items = tvItems(titles, discType: discType, season: 1, startEpisode: 1)
        let episodes = items.filter { $0.role == .episode }
        let longExtras = items.filter { $0.role == .extra && $0.title.durationSeconds >= 70 * 60 }
        return episodes.count >= 2 && longExtras.isEmpty
    }
}

// MARK: - Private

private extension DiscPlanner {
    /// Extras nobody has labelled are bonus features, unless one is longer than an episode (a double-length finale).
    static func markingBonuses(in plan: DiscPlan, isTV: Bool) -> DiscPlan {
        let shortest = plan.items.filter { $0.role == .episode }.map(\.title.durationSeconds).min()
        var plan = plan
        for index in plan.items.indices where plan.items[index].role == .extra && plan.items[index].bonus == nil {
            if isTV, let shortest, plan.items[index].title.durationSeconds > shortest { continue }
            plan.items[index].bonus = .other
        }
        return plan
    }

    static func plan(titles: [DiscTitle], match: DiscDBMatch, isTV: Bool) -> DiscPlan? {
        var unclaimed = match.titles
        let items = titles.map { title -> DiscPlan.Item in
            guard let index = unclaimed.firstIndex(where: { isSame(title, $0) }) else {
                return DiscPlan.Item(title: title, role: .extra)
            }
            let entry = unclaimed.remove(at: index)
            switch entry.kind {
            case .episode(let season, let episode):
                return DiscPlan.Item(title: title, role: .episode, season: season, episode: episode, name: entry.name)
            case .feature:
                return DiscPlan.Item(title: title, role: isTV ? .extra : .feature, name: entry.name)
            case .playAll:
                return DiscPlan.Item(title: title, role: .playAll, name: entry.name)
            case .bonus(let kind):
                return DiscPlan.Item(title: title, role: .extra, name: entry.name, bonus: kind)
            case .extra:
                return DiscPlan.Item(title: title, role: .extra, name: entry.name)
            }
        }
        let wanted = items.contains { $0.role == .episode || $0.role == .feature }
        let ordered = items.sorted { ($0.episode ?? .max, $0.title.number) < ($1.episode ?? .max, $1.title.number) }
        return wanted ? DiscPlan(items: ordered, source: .discDB) : nil
    }

    static func isSame(_ title: DiscTitle, _ entry: DiscDBMatch.Title) -> Bool {
        guard abs(title.durationSeconds - entry.durationSeconds) <= 2 else { return false }
        if let file = title.playlistFile, let source = entry.sourceFile {
            return file == source
        }
        guard title.sizeBytes > 0, entry.sizeBytes > 0 else { return title.number == entry.index }
        return abs(Double(title.sizeBytes - entry.sizeBytes)) <= Double(entry.sizeBytes) * 0.01
    }

    static func tvItems(_ titles: [DiscTitle], discType: DiscType, season: Int, startEpisode: Int) -> [DiscPlan.Item] {
        var roles = baseRoles(titles, discType: discType)
        let candidates = titles.filter { roles[$0.number] == nil }
        guard let length = episodeLength(candidates.map(\.durationSeconds)) else {
            return titles.map { DiscPlan.Item(title: $0, role: roles[$0.number] ?? .extra) }
        }

        let isEpisodeLength = { (t: DiscTitle) in isNear(t.durationSeconds, length) }
        let episodes = candidates.filter(isEpisodeLength)
        let episodeSeconds = episodes.map(\.durationSeconds).reduce(0, +)

        for title in candidates {
            if isEpisodeLength(title) {
                roles[title.number] = .episode
            } else if Double(title.durationSeconds) >= Double(length) * longFactor,
                      episodes.count >= 2,
                      isPlayAll(title, episodes: episodes, episodeSeconds: episodeSeconds, discType: discType) {
                roles[title.number] = .playAll
            } else {
                roles[title.number] = .extra
            }
        }

        var next = startEpisode
        return titles
            .map { DiscPlan.Item(title: $0, role: roles[$0.number] ?? .extra) }
            .sorted { playbackOrder($0, $1, discType: discType) }
            .map { item in
                guard item.role == .episode else { return item }
                defer { next += 1 }
                return DiscPlan.Item(title: item.title, role: .episode, season: season, episode: next)
            }
    }

    static func movieItems(_ titles: [DiscTitle], discType: DiscType) -> [DiscPlan.Item] {
        var roles = baseRoles(titles, discType: discType)
        let candidates = titles.filter { roles[$0.number] == nil }
        let feature = HeuristicTitleSuggester().suggest(from: candidates)
        for title in candidates {
            if title.number == feature?.number {
                roles[title.number] = .feature
            } else if let feature, title.durationSeconds >= max(60 * 60, feature.durationSeconds * 3 / 4) {
                roles[title.number] = .alternate
            } else {
                roles[title.number] = .extra
            }
        }
        return titles.map { DiscPlan.Item(title: $0, role: roles[$0.number] ?? .extra) }
    }

    static func baseRoles(_ titles: [DiscTitle], discType: DiscType) -> [Int: DiscPlan.Role] {
        var roles: [Int: DiscPlan.Role] = [:]
        var kept: [DiscTitle] = []
        for title in titles {
            if title.durationSeconds < minimumSeconds {
                roles[title.number] = .extra
            } else if kept.contains(where: { isDuplicate(title, of: $0, discType: discType) }) {
                roles[title.number] = .duplicate
            } else {
                kept.append(title)
            }
        }
        return roles
    }

    static func isDuplicate(_ a: DiscTitle, of b: DiscTitle, discType: DiscType) -> Bool {
        if discType != .dvd, let mapA = a.segmentsMap, mapA == b.segmentsMap { return true }
        return a.sizeBytes > 0 && a.sizeBytes == b.sizeBytes
            && a.durationSeconds == b.durationSeconds && a.chapters == b.chapters
    }

    static func playbackOrder(_ a: DiscPlan.Item, _ b: DiscPlan.Item, discType: DiscType) -> Bool {
        guard discType != .dvd else { return a.title.number < b.title.number }
        let first = { (item: DiscPlan.Item) in
            item.title.segmentsMap.flatMap { map in Int(map.prefix { $0.isNumber }) } ?? .max
        }
        return (first(a), a.title.number) < (first(b), b.title.number)
    }

    static func isPlayAll(_ title: DiscTitle, episodes: [DiscTitle], episodeSeconds: Int, discType: DiscType) -> Bool {
        let slack = max(30 * episodes.count, episodeSeconds / 50)
        if abs(title.durationSeconds - episodeSeconds) <= slack { return true }
        guard discType != .dvd, let map = title.segmentsMap else { return false }
        let segments = Set(map.split(separator: ","))
        let covered = episodes.filter { episode in
            guard let episodeMap = episode.segmentsMap else { return false }
            return Set(episodeMap.split(separator: ",")).isSubset(of: segments)
        }
        return covered.count >= 2
    }

    static func episodeLength(_ durations: [Int]) -> Int? {
        let groups = durations.map { center in durations.filter { isNear($0, center) } }
        let best = groups.max { score($0) < score($1) }
        guard let best, score(best) > 0 else { return durations.max() }
        let length = best.sorted()[best.count / 2]
        // A play-all is never longer than the episodes in it, so a much longer title next to a few short ones
        // is the episode and they are featurettes (a feature-length pilot and its extras).
        if length < featuretteSeconds,
           let episode = durations.first(where: { Double($0) > Double(best.reduce(0, +)) * 1.25 }) {
            return episode
        }
        return length
    }

    static func score(_ group: [Int]) -> Int {
        group.count >= 2 ? group.reduce(0, +) : 0
    }

    static func isNear(_ duration: Int, _ center: Int) -> Bool {
        abs(Double(duration - center)) <= Double(center) * episodeTolerance
    }
}
