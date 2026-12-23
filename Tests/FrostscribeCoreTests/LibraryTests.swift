//
//  LibraryTests.swift
//  FrostscribeCoreTests
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation
import Testing
@testable import FrostscribeCore

@Suite("Library")
struct LibraryTests {
    static func element(_ id: [UInt8], _ body: [UInt8]) -> [UInt8] {
        id + [0x80 | UInt8(body.count)] + body
    }

    static func matroska(height: UInt16, seconds: Double) -> Data {
        let header = element([0x1A, 0x45, 0xDF, 0xA3], element([0x42, 0x82], Array("matroska".utf8)))
        let scale = element([0x2A, 0xD7, 0xB1], [0x0F, 0x42, 0x40])
        let duration = element([0x44, 0x89], withUnsafeBytes(of: (seconds * 1000).bitPattern.bigEndian, Array.init))
        let info = element([0x15, 0x49, 0xA9, 0x66], scale + duration)
        let audio = element([0xAE], element([0x83], [0x02]))
        let video = element([0xAE], element([0x83], [0x01]) + element([0xE0],
            element([0xB0], [0x05, 0x00]) + element([0xBA], [UInt8(height >> 8), UInt8(height & 0xFF)])))
        let tracks = element([0x16, 0x54, 0xAE, 0x6B], audio + video)
        let cluster = [0x1F, 0x43, 0xB6, 0x75, 0x81, 0x00] as [UInt8]
        let segment = [0x18, 0x53, 0x80, 0x67, 0x01, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF] + info + tracks + cluster
        return Data(header + segment)
    }

    @Test func readsMatroskaHeightAndDuration() {
        #expect(MediaInfo.matroska(Self.matroska(height: 720, seconds: 2576.4)) == MediaInfo(height: 720, durationSeconds: 2576))
        #expect(MediaInfo.matroska(Data([0x00, 0x01])) == MediaInfo())
    }

    @Test(arguments: [
        (DiscType.dvd, 480, true), (.dvd, 720, false), (.dvd, 1080, false),
        (.bluray, 720, true), (.bluray, 1080, false), (.bluray, 2160, false),
        (.uhd, 1080, true), (.uhd, 2160, false),
    ])
    func decidesWhenARipIsWorthIt(disc: DiscType, height: Int, expected: Bool) {
        let copy = LibraryCopy(url: URL(fileURLWithPath: "/x.mkv"), info: MediaInfo(height: height))
        #expect(copy.isWorthReplacing(with: disc) == expected)
    }

    @Test func alignsDiscEpisodesToLibraryByRuntime() {
        let copies = [(1, 2576), (2, 2579), (3, 2551), (4, 2580), (5, 2600)].map {
            LibraryCopy(url: URL(fileURLWithPath: "/S06E0\($0.0).mkv"), episode: $0.0, info: MediaInfo(height: 720, durationSeconds: $0.1))
        }
        let disc = DiscPlannerTests.psychSeason3Disc1.prefix(4).map { $0 }
        #expect(Library.alignedStart(of: disc, in: copies) == 1)
        #expect(Library.alignedStart(of: disc, in: Array(copies.prefix(0))) == nil)
        let other = disc.map { var t = $0; t.duration = "0:21:00"; return t }
        #expect(Library.alignedStart(of: other, in: copies) == nil)
    }

    @Test func findsCopiesInTheSeasonFolder() async throws {
        let tv = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: tv) }
        let season = tv.appending(path: "Psych/Season 06")
        try FileManager.default.createDirectory(at: season, withIntermediateDirectories: true)
        try Self.matroska(height: 480, seconds: 2576).write(to: season.appending(path: "S06E01.mkv"))
        try Data().write(to: season.appending(path: "notes.txt"))

        let id = DiscIdentification(title: "Psych", year: "2006", isTV: true)
        let copies = await Library.copies(of: id, season: 6, config: Config(mediaServer: .plex, tvDir: tv.path))
        #expect(copies.map(\.episode) == [1])
        #expect(copies.first?.info == MediaInfo(height: 480, durationSeconds: 2576))
        #expect(copies.first?.isWorthReplacing(with: .dvd) == true)
    }
}
