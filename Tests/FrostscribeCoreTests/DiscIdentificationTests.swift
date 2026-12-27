//
//  DiscIdentificationTests.swift
//  FrostscribeCoreTests
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation
import Testing
@testable import FrostscribeCore

@Suite("DiscLabel")
struct DiscLabelTests {
    @Test(arguments: [
        ("PSYCH_S6_D2", DiscLabel(title: "Psych", season: 6, disc: 2)),
        ("PSYCH_SEASON_6_DISC_2", DiscLabel(title: "Psych", season: 6, disc: 2)),
        ("THE_OFFICE_S3D1", DiscLabel(title: "The Office", season: 3, disc: 1)),
        ("BREAKING_BAD_S01_DISC_4", DiscLabel(title: "Breaking Bad", season: 1, disc: 4)),
        ("24_S1_D1", DiscLabel(title: "24", season: 1, disc: 1)),
        ("THE_DARK_KNIGHT", DiscLabel(title: "The Dark Knight")),
        ("SE7EN_WS", DiscLabel(title: "Se7En")),
        ("INCEPTION_BLURAY", DiscLabel(title: "Inception")),
        ("STAR_TREK_TNG_S5_BD3", DiscLabel(title: "Star Trek Tng", season: 5, disc: 3)),
        ("GILMORE GIRLS SEASON TWO DISC 1", DiscLabel(title: "Gilmore Girls", season: 2, disc: 1)),
        ("GILMORE_GIRLS_SEASON_ONE_DISC_4", DiscLabel(title: "Gilmore Girls", season: 1, disc: 4)),
        ("GILMORE GIRLS SEASON TWENTY-ONE DISC TWELVE", DiscLabel(title: "Gilmore Girls", season: 21, disc: 12)),
        ("PSYCH SEASON SIX", DiscLabel(title: "Psych", season: 6)),
    ])
    func parses(raw: String, expected: DiscLabel) {
        #expect(DiscLabel(raw) == expected)
    }
}

@Suite("DiscVolume")
struct DiscVolumeTests {
    @Test func contentHashMatchesTheDiscDBServer() {
        let files: [(name: String, size: Int64)] = [
            ("VIDEO_TS.IFO", 12288), ("VTS_01_1.VOB", 1_073_709_056), ("VIDEO_TS.BUP", 12288),
            ("VTS_01_0.IFO", 36864), ("VTS_01_2.VOB", 524_288_000),
        ]
        #expect(DiscVolume.contentHash(of: files) == "0EB5EB236EB80986B6424B2DC74AC7EF")
    }

    @Test func hashesBlurayStreamsOnly() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let stream = root.appending(path: "BDMV/STREAM")
        try FileManager.default.createDirectory(at: stream, withIntermediateDirectories: true)
        try Data(count: 10).write(to: stream.appending(path: "00001.m2ts"))
        try Data(count: 20).write(to: stream.appending(path: "00000.m2ts"))
        try Data(count: 99).write(to: stream.appending(path: "notes.txt"))
        defer { try? FileManager.default.removeItem(at: root) }

        let expected = DiscVolume.contentHash(of: [("00000.m2ts", 20), ("00001.m2ts", 10)])
        #expect(DiscVolume(url: root).contentHash == expected)
        #expect(DiscVolume(url: root).lookupHashes == [expected])
    }

    @Test func looksUpDVDsByAllFilesThenByVOBsOnly() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let video = root.appending(path: "VIDEO_TS")
        try FileManager.default.createDirectory(at: video, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let files: [(name: String, size: Int64)] = [
            ("VIDEO_TS.IFO", 10), ("VTS_01_0.BUP", 20), ("VTS_01_0.IFO", 20), ("VTS_01_0.VOB", 30), ("VTS_01_1.VOB", 40),
        ]
        for file in files {
            try Data(count: Int(file.size)).write(to: video.appending(path: file.name))
        }

        let volume = DiscVolume(url: root)
        let official = DiscVolume.contentHash(of: files)
        #expect(volume.contentHash == official)
        #expect(volume.lookupHashes == [official, DiscVolume.contentHash(of: Array(files.suffix(2)))])
    }
}

@Suite("DiscPlanner")
struct DiscPlannerTests {
    static func title(_ number: Int, _ duration: String, _ size: Int, file: String? = nil, segments: String? = nil) -> DiscTitle {
        DiscTitle(number: number, name: "t\(number)", duration: duration, chapters: "8",
                  sizeBytes: size, segmentsMap: segments, playlistFile: file)
    }

    static let psychSeason3Disc1: [DiscTitle] = [
        title(0, "0:42:56", 1_526_456_320, file: "01"),
        title(1, "0:42:59", 1_566_353_408, file: "02"),
        title(2, "0:42:31", 1_484_507_136, file: "03"),
        title(3, "0:43:00", 1_537_617_920, file: "04"),
        title(4, "2:51:26", 6_114_934_784, file: "05"),
        title(5, "0:08:18", 268_120_064, file: "08"),
        title(6, "0:00:33", 18_024_448, file: "09"),
        title(7, "0:26:01", 845_723_648, file: "10"),
        title(8, "0:05:23", 175_966_208, file: "11"),
        title(9, "0:03:05", 100_233_216, file: "12"),
        title(10, "0:35:02", 1_139_947_520, file: "17"),
        title(11, "0:01:10", 45_084_672, file: "18"),
        title(12, "0:08:50", 340_228_096, file: "28"),
    ]

    @Test func findsEpisodesAndSkipsPlayAllOnPsych() {
        let plan = DiscPlanner.plan(titles: Self.psychSeason3Disc1, discType: .dvd, isTV: true, season: 3, startEpisode: 5)
        let episodes = plan.items.filter { $0.role == .episode }
        #expect(episodes.map(\.title.number) == [0, 1, 2, 3])
        #expect(episodes.map(\.episode) == [5, 6, 7, 8])
        #expect(plan.items.first { $0.title.number == 4 }?.role == .playAll)
        #expect(plan.items.first { $0.title.number == 10 }?.role == .extra)
        #expect(plan.source == .rules)
    }

    @Test func detectsTVStructure() {
        #expect(DiscPlanner.looksLikeTV(Self.psychSeason3Disc1, discType: .dvd))
        let movie = [
            Self.title(0, "2:08:11", 30_000_000_000), Self.title(1, "0:12:03", 900_000_000),
            Self.title(2, "0:11:40", 850_000_000), Self.title(3, "0:24:00", 1_500_000_000),
        ]
        #expect(!DiscPlanner.looksLikeTV(movie, discType: .bluray))
        let plan = DiscPlanner.plan(titles: movie, discType: .bluray, isTV: false, season: 1, startEpisode: 1)
        #expect(plan.wanted.map(\.title.number) == [0])
    }

    @Test func dropsBlurayDuplicatesAndSegmentPlayAll() {
        let titles = [
            Self.title(0, "0:22:10", 5_000_000_000, segments: "10"),
            Self.title(1, "0:22:40", 5_100_000_000, segments: "11"),
            Self.title(2, "0:21:55", 4_900_000_000, segments: "12"),
            Self.title(3, "0:22:10", 5_000_000_000, segments: "10"),
            Self.title(4, "1:10:00", 15_000_000_000, segments: "10,11,12,30"),
        ]
        let plan = DiscPlanner.plan(titles: titles, discType: .bluray, isTV: true, season: 6, startEpisode: 1)
        let roles = Dictionary(uniqueKeysWithValues: plan.items.map { ($0.title.number, $0.role) })
        #expect(roles == [0: .episode, 1: .episode, 2: .episode, 3: .duplicate, 4: .playAll])
    }

    @Test func keepsSameLengthEpisodesAndOrdersBlurayBySegment() {
        let gilmoreSeason3 = [
            Self.title(0, "0:44:32", 7_744_770_048, file: "00005.mpls", segments: "12"),
            Self.title(1, "0:44:30", 7_911_462_912, file: "00004.mpls", segments: "11"),
            Self.title(2, "0:44:29", 7_907_254_272, file: "00000.mpls", segments: "3"),
            Self.title(3, "0:06:03", 207_937_536, file: "00008.mpls", segments: "7,8"),
            Self.title(4, "0:44:28", 7_905_884_160, file: "00002.mpls", segments: "1"),
            Self.title(5, "0:44:22", 7_887_808_512, file: "00003.mpls", segments: "2"),
            Self.title(6, "0:41:30", 7_537_367_040, file: "00001.mpls", segments: "0"),
        ]
        let plan = DiscPlanner.plan(titles: gilmoreSeason3, discType: .bluray, isTV: true, season: 3, startEpisode: 13)
        let episodes = plan.items.filter { $0.role == .episode }
        #expect(episodes.map(\.title.number) == [6, 4, 5, 2, 1, 0])
        #expect(episodes.map(\.episode) == [13, 14, 15, 16, 17, 18])
        #expect(!plan.items.contains { $0.role == .duplicate })
    }

    @Test func flagsByteIdenticalDVDTitlesAsDuplicates() {
        var otherChapters = Self.title(3, "0:44:29", 1_600_000_000)
        otherChapters.chapters = "5"
        let titles = [
            Self.title(0, "0:44:29", 1_600_000_000),
            Self.title(1, "0:44:30", 1_600_400_000),
            Self.title(2, "0:44:29", 1_600_000_000),
            otherChapters,
        ]
        let plan = DiscPlanner.plan(titles: titles, discType: .dvd, isTV: true, season: 3, startEpisode: 1)
        #expect(plan.items.map(\.role) == [.episode, .episode, .duplicate, .episode])
    }

    @Test func prefersTheDiscDBMapping() {
        let match = DiscDBMatch(title: "Psych", year: 2006, isSeries: true, tmdbId: 1447, titles: [
            .init(index: 0, durationSeconds: 2576, sizeBytes: 1_526_456_320, sourceFile: "01", kind: .episode(season: 3, episode: 1), name: "Ghosts"),
            .init(index: 4, durationSeconds: 10286, sizeBytes: 6_114_934_784, sourceFile: "05", kind: .playAll, name: "Play All"),
            .init(index: 7, durationSeconds: 1561, sizeBytes: 845_723_648, sourceFile: "10", kind: .extra, name: "Deleted Scenes"),
        ])
        let plan = DiscPlanner.plan(titles: Self.psychSeason3Disc1, discType: .dvd, isTV: true, season: 3, startEpisode: 9, match: match)
        #expect(plan.source == .discDB)
        #expect(plan.wanted.map(\.title.number) == [0])
        #expect(plan.wanted.first?.name == "Ghosts")
        #expect(plan.wanted.first?.episode == 1)
        #expect(plan.items.first { $0.title.number == 4 }?.role == .playAll)
    }

    @Test func picksThePilotOverFeaturettesWithoutACatalogMatch() {
        let titles = [
            Self.title(0, "1:06:02", 2_550_978_560), Self.title(1, "0:02:57", 118_069_248),
            Self.title(2, "0:07:40", 306_429_952), Self.title(3, "0:07:24", 295_884_800),
            Self.title(4, "0:09:42", 387_960_832), Self.title(5, "0:06:53", 275_464_192),
            Self.title(6, "0:03:25", 136_241_152), Self.title(7, "0:07:46", 311_359_488),
            Self.title(8, "1:17:45", 3_444_441_088),
        ]
        let plan = DiscPlanner.plan(titles: titles, discType: .dvd, isTV: true, season: 1, startEpisode: 1)
        #expect(plan.wanted.map(\.title.number) == [0])
    }

    @Test func keepsShortEpisodesNextToTheirPlayAll() {
        let titles = (0..<6).map { Self.title($0, "0:07:1\($0)", 300_000_000 + $0) } + [Self.title(6, "0:43:15", 1_800_000_000)]
        let plan = DiscPlanner.plan(titles: titles, discType: .dvd, isTV: true, season: 1, startEpisode: 1)
        #expect(plan.wanted.map(\.title.number) == [0, 1, 2, 3, 4, 5])
    }

    @Test func prefersAnExactSeriesTitleOverAPartialMovieTitle() {
        let series = TMDBClient.SearchResult(id: 1447, title: "Psych", year: "2006", mediaType: .tv)
        let movie = TMDBClient.SearchResult(id: 457840, title: "Psych: The Movie", year: "2017", mediaType: .movie)
        #expect(DiscIdentifier.pick(from: [movie, series], query: "Psych", preferTV: false)?.id == 1447)
        #expect(DiscIdentifier.pick(from: [series, movie], query: "Psych The Movie", preferTV: false)?.id == 457840)
        #expect(DiscIdentifier.pick(from: [movie, series], query: "Psych", preferTV: true)?.id == 1447)
        #expect(DiscIdentifier.pick(from: [movie, series], query: "PSYCH D1", preferTV: false)?.id == 457840)
    }

    @Test func ripsOnlyThePilotOnPsychSeason1Disc1() {
        let titles = [
            Self.title(0, "1:06:02", 2_550_978_560),
            Self.title(2, "0:07:40", 306_429_952),
            Self.title(4, "0:09:42", 387_960_832),
            Self.title(8, "1:17:45", 3_444_441_088),
        ]
        let match = DiscDBMatch(title: "Psych", year: 2006, isSeries: true, tmdbId: 1447, titles: [
            .init(index: 0, durationSeconds: 3962, sizeBytes: 2_550_978_560, sourceFile: "01", kind: .episode(season: 1, episode: 1), name: "Pilot"),
            .init(index: 18, durationSeconds: 4665, sizeBytes: 3_444_441_088, sourceFile: "20", kind: .extra, name: "International Pilot"),
        ])
        let plan = DiscPlanner.plan(titles: titles, discType: .dvd, isTV: true, season: 1, startEpisode: 1, match: match)
        #expect(plan.source == .discDB)
        #expect(plan.wanted.map(\.title.number) == [0])
        #expect(plan.wanted.first?.episode == 1)
        #expect(plan.items.first { $0.title.number == 8 }?.name == "International Pilot")
    }

    @Test func numbersFromCatalogStartWhenTitlesDoNotPair() {
        let match = DiscDBMatch(title: "Gilmore Girls", year: 2000, isSeries: true, tmdbId: 4586, titles: [
            .init(index: 1, durationSeconds: 100, sizeBytes: 100, sourceFile: "nope", kind: .episode(season: 1, episode: 22), name: "Love, Daisies and Troubadours"),
            .init(index: 0, durationSeconds: 100, sizeBytes: 100, sourceFile: "nope-2", kind: .episode(season: 1, episode: 21), name: "I Can't Get Started"),
        ])
        let titles = [
            Self.title(0, "0:42:56", 1_500_000_000),
            Self.title(1, "0:42:50", 1_480_000_000),
        ]
        let plan = DiscPlanner.plan(titles: titles, discType: .dvd, isTV: true, season: 1, startEpisode: 21, match: match)
        #expect(match.startEpisode == 21)
        #expect(plan.source == .rules)
        #expect(plan.wanted.map(\.episode) == [21, 22])
    }
}

@Suite("TheDiscDB")
struct TheDiscDBTests {
    @Test func parsesMatchingDisc() throws {
        let json = """
        {"data":{"mediaItems":{"nodes":[{"title":"Psych","year":2006,"type":"Series","externalids":{"tmdb":"1447"},
        "releases":[{"discs":[
          {"disc":{"contentHash":"AAAA","titles":[]}},
          {"disc":{"contentHash":"2D0F39D887F0FB1A9660148D69F490CA","titles":[
            {"index":0,"duration":"0:42:56","size":1526456320,"sourceFile":"01","item":{"title":"Ghosts","type":"Episode","season":"3","episode":"1"}},
            {"index":4,"duration":"2:51:26","size":6114934784,"sourceFile":"05","item":{"title":"Play All","type":"Extra","season":null,"episode":null}},
            {"index":23,"duration":"0:00:23","size":17776640,"sourceFile":"30","item":null}
          ]}}]}]}]}}}
        """
        let match = try #require(try TheDiscDBClient.parse(Data(json.utf8), contentHash: "2d0f39d887f0fb1a9660148d69f490ca"))
        #expect(match.title == "Psych")
        #expect(match.tmdbId == 1447)
        #expect(match.season == 3)
        #expect(match.titles.map(\.kind) == [.episode(season: 3, episode: 1), .playAll, .extra])
        #expect(match.titles.first?.durationSeconds == 2576)
    }

    @Test func returnsNilWhenNotCatalogued() throws {
        let json = #"{"data":{"mediaItems":{"nodes":[]}}}"#
        #expect(try TheDiscDBClient.parse(Data(json.utf8), contentHash: "X") == nil)
    }
}

@Suite("Next episode")
struct NextEpisodeTests {
    @Test func continuesFromLibraryAndQueue() throws {
        let tv = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tv) }
        let config = Config(mediaServer: .plex, tvDir: tv.path)
        let season = tv.appending(path: "Psych/Season 06")
        try FileManager.default.createDirectory(at: season, withIntermediateDirectories: true)
        try Data().write(to: season.appending(path: "S06E03.mkv"))
        try Data().write(to: season.appending(path: "S05E09.mkv"))

        #expect(DiscIdentifier.nextEpisode(show: "Psych", year: "2006", season: 6, config: config, jobs: []) == 4)

        let queued = RipQueueJob(titleNumber: 1, baseTempPath: "", mediaType: "tvshow", jobLabel: "", discType: "dvd",
                                 titleSizeBytes: 0, outputPath: "", preset: "", encodeTitle: "Psych", episode: "S06E07")
        #expect(DiscIdentifier.nextEpisode(show: "Psych", year: "2006", season: 6, config: config, jobs: [queued]) == 8)
        #expect(DiscIdentifier.nextEpisode(show: "Psych", year: "2006", season: 7, config: config, jobs: [queued]) == 1)
    }

    @Test func usesCatalogStartInsteadOfTheLastRippedEpisode() async throws {
        let tv = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tv) }
        let season = tv.appending(path: "Gilmore Girls/Season 01")
        try FileManager.default.createDirectory(at: season, withIntermediateDirectories: true)
        try Data().write(to: season.appending(path: "S01E16.mkv"))

        let identifier = DiscIdentifier(tmdb: TMDBClient(apiKey: ""), config: Config(mediaServer: .plex, tvDir: tv.path))
        let match = DiscDBMatch(title: "Gilmore Girls", year: 2000, isSeries: true, tmdbId: 4586, titles: [
            .init(index: 1, durationSeconds: 2640, sizeBytes: 1, sourceFile: nil, kind: .episode(season: 1, episode: 22), name: nil),
            .init(index: 0, durationSeconds: 2580, sizeBytes: 1, sourceFile: nil, kind: .episode(season: 1, episode: 21), name: nil),
            .init(index: 2, durationSeconds: 90, sizeBytes: 1, sourceFile: nil, kind: .extra, name: "Trailer"),
        ])
        var catalogued = DiscIdentification(
            title: "Gilmore Girls", year: "2000", isTV: true, season: 1,
            discDBMatch: match, label: DiscLabel(title: "Gilmore Girls", season: 1, disc: 6)
        )
        await identifier.fillSeason(&catalogued)
        #expect(catalogued.catalogStartEpisode == 21)
        #expect(catalogued.startEpisode == 21)
        #expect(catalogued.isNumberingKnown)

        var uncatalogued = DiscIdentification(
            title: "Gilmore Girls", year: "2000", isTV: true, season: 1,
            label: DiscLabel(title: "Gilmore Girls", season: 1, disc: 6)
        )
        await identifier.fillSeason(&uncatalogued)
        #expect(uncatalogued.catalogStartEpisode == nil)
        #expect(uncatalogued.startEpisode == 17)

        catalogued.season = 2
        await identifier.fillSeason(&catalogued)
        #expect(catalogued.catalogStartEpisode == nil)
        #expect(catalogued.startEpisode == 1)
        #expect(!catalogued.isNumberingKnown)
    }
}
