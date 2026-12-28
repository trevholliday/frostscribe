import Foundation
import Testing
@testable import FrostscribeCore

@Suite("TimeLeft")
struct TimeLeftTests {

    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func job(_ id: String, _ status: RipQueueJob.Status, startedSecondsAgo: Double? = nil) -> RipQueueJob {
        RipQueueJob(
            id: id, titleNumber: 0, baseTempPath: "/t", mediaType: "tvshow", jobLabel: id, discType: "dvd",
            titleSizeBytes: 1, outputPath: "/o", preset: "p", encodeTitle: "t", status: status,
            startedAt: startedSecondsAgo.map { now.addingTimeInterval(-$0) }
        )
    }

    @Test func pendingJobsAddUp() {
        let left = TimeLeft.seconds(for: [job("a", .done), job("b", .pending), job("c", .pending)],
                                    estimates: ["a": 100, "b": 200, "c": 300], activeProgress: 0, now: now)
        #expect(left == 500)
    }

    @Test func activeJobOnPaceCountsDown() throws {
        let left = try #require(TimeLeft.seconds(for: [job("a", .ripping, startedSecondsAgo: 150), job("b", .pending)],
                                                 estimates: ["a": 300, "b": 300], activeProgress: 50, now: now))
        #expect(abs(left - 450) < 0.001)
    }

    @Test func slowActiveJobSlowsTheRest() throws {
        let left = try #require(TimeLeft.seconds(for: [job("a", .ripping, startedSecondsAgo: 300), job("b", .pending)],
                                                 estimates: ["a": 300, "b": 300], activeProgress: 50, now: now))
        #expect(left > 450)
    }

    @Test func leftoverProgressFromThePreviousRipIsIgnored() {
        let left = TimeLeft.seconds(for: [job("a", .ripping, startedSecondsAgo: 2)],
                                    estimates: ["a": 300], activeProgress: 100, now: now)
        #expect(left == 300)
    }

    @Test func nothingToShowWithoutActiveJobsOrEstimates() {
        #expect(TimeLeft.seconds(for: [job("a", .done)], estimates: ["a": 1], activeProgress: 0, now: now) == nil)
        #expect(TimeLeft.seconds(for: [job("a", .pending)], estimates: [:], activeProgress: 0, now: now) == nil)
    }

    @Test(arguments: [(2.0, "Almost done"), (31, "About 40 sec left"), (55, "About 1 min left"), (61, "About 2 min left"),
                      (3600, "About 1 hr left"), (3900, "About 1 hr 5 min left")])
    func wording(seconds: Double, expected: String) {
        #expect(TimeLeft.text(seconds) == expected)
    }

    @Test func scanWording() {
        #expect(TimeLeft.scanText(elapsed: 65, expected: nil) == "1:05 so far")
        #expect(TimeLeft.scanText(elapsed: 20, expected: 60) == "About 40 sec left")
        #expect(TimeLeft.scanText(elapsed: 65, expected: 60) == "Almost done")
        #expect(TimeLeft.scanText(elapsed: 90, expected: 60) == "Taking longer than usual")
    }
}

@Suite("ScanHistoryStore")
struct ScanHistoryStoreTests {

    private func withStore(_ body: (ScanHistoryStore) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "scan-history-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try body(ScanHistoryStore(appSupportURL: dir))
    }

    @Test func emptyUntilAScanFinishes() throws {
        try withStore { store in
            #expect(store.expectedSeconds(isBluray: false) == nil)
            try store.record(seconds: 40, isBluray: false)
            #expect(store.expectedSeconds(isBluray: false) == 40)
            #expect(store.expectedSeconds(isBluray: true) == nil)
        }
    }

    @Test func oneSlowScanDoesNotSkewTheEstimate() throws {
        try withStore { store in
            for seconds in [40.0, 42, 600] { try store.record(seconds: seconds, isBluray: false) }
            #expect(store.expectedSeconds(isBluray: false) == 42)
        }
    }

    @Test func keepsOnlyRecentScans() throws {
        try withStore { store in
            for _ in 0..<10 { try store.record(seconds: 500, isBluray: true) }
            for _ in 0..<10 { try store.record(seconds: 90, isBluray: true) }
            #expect(store.expectedSeconds(isBluray: true) == 90)
        }
    }
}
