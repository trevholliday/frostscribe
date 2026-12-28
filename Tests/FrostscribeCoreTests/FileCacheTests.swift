import Foundation
import Testing
@testable import FrostscribeCore

@Suite("Queue file reading")
struct FileCacheTests {

    @Test func plainDatesMatchTheSystemParser() {
        let formatter = ISO8601DateFormatter()
        // Every 9 days and a bit from 1970 to past 2100, covering leap years and century years.
        for step in 0..<5500 {
            let text = formatter.string(from: Date(timeIntervalSince1970: Double(step) * 789_013))
            #expect(Date(plainISO8601: text) == formatter.date(from: text), "\(text)")
        }
    }

    @Test(arguments: ["2026-02-29T00:00:00Z", "2026-13-01T00:00:00Z", "2026-12-28T24:00:00Z", "2026-12-28T10:00:00.5Z",
                      "2026-12-28T10:00:00", "2026-12-28 10:00:00Z", "20a6-12-28T10:00:00Z", ""])
    func otherDatesAreLeftToTheSlowPath(text: String) {
        #expect(Date(plainISO8601: text) == nil)
    }

    @Test func readsAgainOnlyAfterTheFileChanges() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "cache-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: url) }
        var cache = FileCache<String>(), decodes = 0
        func read() throws -> String { try cache.read(url) { decodes += 1; return String(decoding: $0, as: UTF8.self) } }
        try Data("one".utf8).writeAtomically(to: url)
        #expect(try read() == "one"); #expect(try read() == "one"); #expect(decodes == 1)
        try Data("two".utf8).writeAtomically(to: url)
        #expect(try read() == "two"); #expect(decodes == 2)
    }

    @Test func oneManagerSeesAnothersChanges() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "cache-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let app = RipQueueManager(appSupportURL: dir), worker = RipQueueManager(appSupportURL: dir)
        try app.add(RipQueueJob(id: "a", titleNumber: 0, baseTempPath: "/t", mediaType: "movie", jobLabel: "a", discType: "dvd",
                                titleSizeBytes: 1, outputPath: "/o", preset: "p", encodeTitle: "t"))
        #expect(try worker.read().first?.status == .pending)
        try app.markCancelled(id: "a")
        #expect(try worker.read().first?.status == .cancelled)
        try worker.updateStatus(id: "a", status: .done)
        #expect(try app.read().first?.status == .done)
    }
}
