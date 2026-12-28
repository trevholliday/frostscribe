//
//  BonusFeatureTests.swift
//  FrostscribeCoreTests
//
//  Created by Trevor Holliday on 12/28/2026.
//

import Foundation
import Testing
@testable import FrostscribeCore

@Suite("Bonus features")
struct BonusFeatureTests {

    private var config: Config {
        var config = Config()
        config.tvDir = "/tv"
        config.moviesDir = "/movies"
        config.mediaServer = .jellyfin
        return config
    }

    private let psych = DiscIdentification(title: "Psych", year: "2006", isTV: true, season: 3, label: DiscLabel(title: "Psych", disc: 2))

    private func item(_ number: Int, _ name: String? = nil, bonus: BonusKind? = .other) -> DiscPlan.Item {
        let title = DiscTitle(number: number, name: "t", duration: "0:08:18", chapters: "1", sizeBytes: 100)
        return DiscPlan.Item(title: title, role: bonus == nil ? .episode : .extra, name: name, bonus: bonus)
    }

    private func jobs(_ items: [DiscPlan.Item], isTaken: (RipQueueJob) -> Bool = { _ in false }) -> [RipQueueJob] {
        RipQueueJob.jobs(for: items, identification: psych, scan: DiscScanResult(titles: [], discName: nil, discType: .dvd),
                         config: config, audioTracks: [2], isTaken: isTaken)
    }

    @Test func sortsCatalogLabelsIntoKinds() {
        #expect(BonusKind(catalogType: "DeletedScene", name: "x") == .deletedScene)
        #expect(BonusKind(catalogType: "Extra", name: "Gag Reel") == .other)
        #expect(BonusKind(catalogType: "Extra", name: "The Making of Jaws") == .behindTheScenes)
        #expect(BonusKind(catalogType: "Extra", name: "Interview with James Roday") == .interview)
    }

    @Test func extrasNeverUseUpAnEpisodeNumber() {
        let result = jobs([item(5, "Gag Reel"), item(0, bonus: nil), item(1, bonus: nil)])
        #expect(result.map(\.episode) == ["S03E01", "S03E02", "Gag Reel"])
        #expect(result.map(\.audioTracks) == [[2], [2], nil])
    }

    @Test func savesInsideTheSeasonFolder() {
        let job = jobs([item(5, "Deleted Scenes: Murder? ... Anyone?", bonus: .deletedScene)])[0]
        #expect(job.outputPath == "/tv/Psych (2006)/Season 03/deleted scenes/Deleted Scenes - Murder ... Anyone.mkv")
    }

    @Test func savesBesideTheMovie() {
        let movie = DiscIdentification(title: "Jaws", year: "1975", isTV: false)
        let job = RipQueueJob.jobs(for: [item(0, bonus: nil), item(3, "Shark Tales", bonus: .featurette)], identification: movie,
                                   scan: DiscScanResult(titles: [], discName: nil, discType: .dvd), config: config)
        #expect(job.map(\.outputPath) == ["/movies/Jaws (1975)/Jaws (1975).mkv", "/movies/Jaws (1975)/featurettes/Shark Tales.mkv"])
    }

    @Test func repeatedNamesNeverOverwriteEachOther() {
        let result = jobs([item(5, "Psychouts"), item(6, "psychouts", bonus: .featurette), item(7, "Gag Reel")]) {
            $0.outputPath.hasSuffix("/Gag Reel.mkv")
        }
        #expect(result.map(\.episode) == ["Psychouts", "psychouts (2)", "Gag Reel (2)"])
        #expect(Set(result.map { $0.jobLabel.lowercased() }).count == 3)
    }

    @Test func unnamedExtrasSayWhichDiscTheyCameFrom() {
        #expect(jobs([item(4), item(5, "  ")]).map(\.episode) == ["Disc 2 Bonus 5", "Disc 2 Bonus 6"])
    }

    @Test(arguments: [("a/b\\c|d", "a-b-c-d"), ("  ..Hi.. ", "Hi"), ("???", "Bonus"), ("Say \"Hi\"", "Say 'Hi'"), ("Tab\tme", "Tabme")])
    func makesNamesSafeForNetworkDrives(name: String, expected: String) {
        #expect(PathBuilder.safeFileName(name) == expected)
    }

    @Test func aDoubleLengthFinaleIsNotABonusFeature() {
        let title = DiscPlannerTests.title
        let plan = DiscPlanner.plan(titles: [
            title(0, "0:42:00", 1_500_000_000, nil, nil), title(1, "0:43:00", 1_510_000_000, nil, nil),
            title(2, "0:42:30", 1_520_000_000, nil, nil), title(3, "1:15:00", 2_700_000_000, nil, nil),
            title(4, "0:08:00", 280_000_000, nil, nil),
        ], discType: .dvd, isTV: true, season: 1, startEpisode: 1)
        #expect(plan.items.first { $0.id == 3 }?.bonus == nil)
        #expect(plan.items.first { $0.id == 4 }?.bonus == .other)
    }

    @Test func onlyAWholeCodeCountsAsAnEpisode() {
        #expect(EpisodeCode.isCode("S06E02"))
        #expect(!EpisodeCode.isCode("Deleted Scenes S06E02"))
        #expect(!EpisodeCode.isCode(nil))
    }

    @Test func findsBonusFeaturesAlreadySaved() async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        var config = config
        config.tvDir = root.path
        let folder = root.appending(path: "Psych (2006)/Season 03/other")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: "Gag Reel.mkv"))
        #expect(await Library.bonusNames(of: psych, season: 3, config: config) == ["gag reel"])
        #expect(await Library.bonusNames(of: psych, season: 4, config: config).isEmpty)
    }
}
