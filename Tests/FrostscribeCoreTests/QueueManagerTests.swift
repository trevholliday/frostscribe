import Testing
@testable import FrostscribeCore
import Foundation

@Suite("QueueManager")
struct QueueManagerTests {
    private func makeTemp() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appending(path: "frostscribe-test-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: - Read empty queue

    @Test func readReturnsEmptyWhenNoFile() throws {
        let qm = QueueManager(appSupportURL: makeTemp())
        let jobs = try qm.read()
        #expect(jobs.isEmpty)
    }

    // MARK: - Add

    @Test func addCreatesJob() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)

        try qm.add(
            input: URL(fileURLWithPath: "/tmp/input.mkv"),
            output: URL(fileURLWithPath: "/tmp/output.mkv"),
            preset: "H.265 MKV 1080p30",
            title: "The Matrix"
        )

        let jobs = try qm.read()
        #expect(jobs.count == 1)
        #expect(jobs[0].title == "The Matrix")
        #expect(jobs[0].status == .pending)
        #expect(jobs[0].progress == "—")
    }

    @Test func addMultipleJobsPreservesOrder() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)

        try qm.add(input: URL(fileURLWithPath: "/a.mkv"), output: URL(fileURLWithPath: "/a-out.mkv"), preset: "preset", title: "Alpha")
        try qm.add(input: URL(fileURLWithPath: "/b.mkv"), output: URL(fileURLWithPath: "/b-out.mkv"), preset: "preset", title: "Beta")

        let jobs = try qm.read()
        #expect(jobs.count == 2)
        #expect(jobs[0].title == "Alpha")
        #expect(jobs[1].title == "Beta")
    }

    @Test func addWithEpisodeLabel() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)

        try qm.add(
            input: URL(fileURLWithPath: "/tmp/input.mkv"),
            output: URL(fileURLWithPath: "/tmp/output.mkv"),
            preset: "preset",
            title: "Breaking Bad",
            episode: "S01E01"
        )

        let jobs = try qm.read()
        #expect(jobs[0].episode == "S01E01")
        #expect(jobs[0].label == "Breaking Bad — S01E01")
    }

    // MARK: - Update status

    @Test func updateStatusToDone() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)
        try qm.add(input: URL(fileURLWithPath: "/a.mkv"), output: URL(fileURLWithPath: "/a-out.mkv"), preset: "p", title: "Alpha")
        let id = try qm.read()[0].id

        try qm.updateStatus(id: id, status: .done, completedAt: .now)

        let jobs = try qm.read()
        #expect(jobs[0].status == .done)
        #expect(jobs[0].completedAt != nil)
    }

    @Test func updateStatusToEncoding() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)
        try qm.add(input: URL(fileURLWithPath: "/a.mkv"), output: URL(fileURLWithPath: "/a-out.mkv"), preset: "p", title: "Alpha")
        let id = try qm.read()[0].id

        try qm.updateStatus(id: id, status: .encoding)

        let jobs = try qm.read()
        #expect(jobs[0].status == .encoding)
    }

    @Test func updateStatusIgnoresUnknownID() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)
        try qm.add(input: URL(fileURLWithPath: "/a.mkv"), output: URL(fileURLWithPath: "/a-out.mkv"), preset: "p", title: "Alpha")

        try qm.updateStatus(id: UUID().uuidString, status: .done)

        let jobs = try qm.read()
        #expect(jobs[0].status == .pending)
    }

    // MARK: - Update progress

    @Test func updateProgress() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)
        try qm.add(input: URL(fileURLWithPath: "/a.mkv"), output: URL(fileURLWithPath: "/a-out.mkv"), preset: "p", title: "Alpha")
        let id = try qm.read()[0].id

        try qm.updateProgress(id: id, progress: "42.5%")

        let jobs = try qm.read()
        #expect(jobs[0].progress == "42.5%")
    }

    // MARK: - Active jobs

    @Test func activeJobsFiltersCorrectly() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)
        try qm.add(input: URL(fileURLWithPath: "/a.mkv"), output: URL(fileURLWithPath: "/a-out.mkv"), preset: "p", title: "Alpha")
        try qm.add(input: URL(fileURLWithPath: "/b.mkv"), output: URL(fileURLWithPath: "/b-out.mkv"), preset: "p", title: "Beta")

        let firstID = try qm.read()[0].id
        try qm.updateStatus(id: firstID, status: .done)

        let active = try qm.activeJobs()
        #expect(active.count == 1)
        #expect(active[0].title == "Beta")
    }

    // MARK: - isActive property

    @Test func isActiveTrueForPendingAndEncoding() {
        let pending  = EncodeJob(title: "A", input: "/a", output: "/b", preset: "p", status: .pending)
        let encoding = EncodeJob(title: "A", input: "/a", output: "/b", preset: "p", status: .encoding)
        let done     = EncodeJob(title: "A", input: "/a", output: "/b", preset: "p", status: .done)
        let error    = EncodeJob(title: "A", input: "/a", output: "/b", preset: "p", status: .error)

        #expect(pending.isActive)
        #expect(encoding.isActive)
        #expect(!done.isActive)
        #expect(!error.isActive)
    }

    @Test func renumberPendingEpisodeUpdatesOutput() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)
        try qm.add(
            input: URL(fileURLWithPath: "/raw/episode.mkv"),
            output: URL(fileURLWithPath: "/Shows/Gilmore Girls (2000)/Season 02/Gilmore Girls (2000) - S02E13.mkv"),
            preset: "preset",
            title: "Gilmore Girls",
            episode: "S02E13"
        )
        let id = try qm.read()[0].id
        try qm.renumber(id: id, season: 2, episode: 9)
        let job = try qm.read()[0]
        #expect(job.episode == "S02E09")
        #expect(job.output.hasSuffix("Season 02/Gilmore Girls (2000) - S02E09.mkv"))
        #expect(job.input == "/raw/episode.mkv")
    }

    @Test func renumberLeavesEncodingJobAlone() throws {
        let dir = makeTemp()
        let qm = QueueManager(appSupportURL: dir)
        try qm.add(
            input: URL(fileURLWithPath: "/raw/episode.mkv"),
            output: URL(fileURLWithPath: "/Shows/Show/Season 02/Show - S02E13.mkv"),
            preset: "preset",
            title: "Show",
            episode: "S02E13"
        )
        let id = try qm.read()[0].id
        try qm.updateStatus(id: id, status: .encoding)
        #expect(throws: RenumberError.notPending) { try qm.renumber(id: id, season: 2, episode: 9) }
        let job = try qm.read()[0]
        #expect(job.episode == "S02E13")
        #expect(job.status == .encoding)
    }

    @Test func renumberPendingRipUpdatesLabel() throws {
        let dir = makeTemp()
        let qm = RipQueueManager(appSupportURL: dir)
        let job = RipQueueJob(
            titleNumber: 1,
            baseTempPath: "/tmp/rip",
            mediaType: "tv",
            jobLabel: "Gilmore Girls — S02E13",
            discType: "dvd",
            titleSizeBytes: 1,
            outputPath: "/Shows/Gilmore Girls (2000)/Season 02/Gilmore Girls (2000) - S02E13.mkv",
            preset: "preset",
            encodeTitle: "Gilmore Girls",
            episode: "S02E13"
        )
        try qm.add(job)
        try qm.renumber(id: job.id, season: 2, episode: 9)
        let loaded = try qm.read()[0]
        #expect(loaded.episode == "S02E09")
        #expect(loaded.jobLabel == "Gilmore Girls — S02E09")
        #expect(loaded.outputPath.hasSuffix("S02E09.mkv"))
        #expect(loaded.baseTempPath == "/tmp/rip")
    }

    @Test func renumberLeavesRippingJobAlone() throws {
        let dir = makeTemp()
        let qm = RipQueueManager(appSupportURL: dir)
        let job = RipQueueJob(
            titleNumber: 1,
            baseTempPath: "/tmp/rip",
            mediaType: "tv",
            jobLabel: "Gilmore Girls — S02E13",
            discType: "dvd",
            titleSizeBytes: 1,
            outputPath: "/Shows/Gilmore Girls (2000)/Season 02/Gilmore Girls (2000) - S02E13.mkv",
            preset: "preset",
            encodeTitle: "Gilmore Girls",
            episode: "S02E13",
            status: .ripping
        )
        try qm.add(job)
        #expect(throws: RenumberError.notPending) { try qm.renumber(id: job.id, season: 2, episode: 9) }
        #expect(try qm.read()[0].episode == "S02E13")
        #expect(try qm.read()[0].jobLabel == "Gilmore Girls — S02E13")
    }

    @Test func renumberRefusesAnEpisodeWaitingInEitherQueue() throws {
        let dir = makeTemp()
        let encodes = QueueManager(appSupportURL: dir)
        let rips = RipQueueManager(appSupportURL: dir)
        let rip = RipQueueJob(
            titleNumber: 1, baseTempPath: "", mediaType: "tvshow", jobLabel: "Show — S01E03", discType: "dvd",
            titleSizeBytes: 1, outputPath: "/Shows/Show/Season 01/S01E03.mkv", preset: "", encodeTitle: "Show", episode: "S01E03"
        )
        try rips.add(rip)
        for code in ["S01E01", "S01E02"] {
            try encodes.add(input: URL(fileURLWithPath: "/raw/\(code).mkv"),
                            output: URL(fileURLWithPath: "/Shows/Show/Season 01/\(code).mkv"),
                            preset: "", title: "Show", episode: code)
        }
        let first = try encodes.read()[0].id
        #expect(throws: RenumberError.episodeTaken("S01E02")) { try encodes.renumber(id: first, season: 1, episode: 2) }
        #expect(throws: RenumberError.episodeTaken("S01E03")) { try encodes.renumber(id: first, season: 1, episode: 3) }
        #expect(throws: RenumberError.episodeTaken("S01E01")) { try rips.renumber(id: rip.id, season: 1, episode: 1) }
        #expect(try encodes.read()[0].episode == "S01E01")
        #expect(try rips.read()[0].episode == "S01E03")
    }

    @Test func renumberRefusesAnExistingFile() throws {
        let dir = makeTemp()
        let season = dir.appending(path: "Show/Season 01")
        try FileManager.default.createDirectory(at: season, withIntermediateDirectories: true)
        try Data().write(to: season.appending(path: "S01E02.mkv"))
        let qm = QueueManager(appSupportURL: dir)
        try qm.add(input: URL(fileURLWithPath: "/raw/a.mkv"), output: season.appending(path: "S01E01.mkv"),
                   preset: "", title: "Show", episode: "S01E01")
        let id = try qm.read()[0].id
        #expect(throws: RenumberError.episodeTaken("S01E02")) { try qm.renumber(id: id, season: 1, episode: 2) }
    }
}
