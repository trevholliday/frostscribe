//
//  StoppedRipTests.swift
//  FrostscribeCoreTests
//
//  Created by Trevor Holliday on 12/28/2026.
//

import Foundation
import Testing
@testable import FrostscribeCore

@Suite("Stopped rips")
struct StoppedRipTests {

    private struct Ejector: DiscEjecting {
        func eject() -> Bool { true }
    }

    /// Writes some data, then fails the way MakeMKV does on a damaged disc.
    private struct DamagedDisc: MakeMKVRunning {
        func scan(onMessage: @escaping @Sendable (String) -> Void) async throws -> DiscScanResult {
            DiscScanResult(titles: [], discName: nil, discType: .dvd)
        }

        func rip(titleNumber: Int, to destination: URL, onMessage: @escaping @Sendable (String) -> Void,
                 onProgress: @escaping @Sendable (Int) -> Void) async throws {
            try Data(count: 40).write(to: destination.appending(path: "t01.mkv"))
            try await Task.sleep(for: .milliseconds(700))
            throw FrostscribeError.makemkvFailed(exitCode: 11)
        }
    }

    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aFailedRipStopsReportingProgress() async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let status = StatusManager(appSupportURL: root)
        let useCase = RipUseCase(runner: DamagedDisc(), status: status, ejector: Ejector())
        let input = RipInput(titleNumber: 1, baseTemp: root, mediaType: .tvshow, jobLabel: "Avatar", discType: .dvd, titleSizeBytes: 100)
        await #expect(throws: (any Error).self) { try await useCase.execute(input, onProgress: { _ in }) }
        #expect(try status.read().status == .idle)
        try await Task.sleep(for: .milliseconds(1200))
        #expect(try status.read().status == .idle)
    }

    @Test(.timeLimit(.minutes(1))) func manyWritersCanSaveAtOnce() async throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        await withTaskGroup(of: Void.self) { group in
            for writer in 0..<8 {
                group.addTask {
                    // Separate managers, like the worker and the app.
                    let status = StatusManager(appSupportURL: root)
                    for _ in 0..<100 { try? status.write(status: .ripping, job: RipJob(type: .tvshow, title: "\(writer)")) }
                }
            }
        }
        #expect(try StatusManager(appSupportURL: root).read().status == .ripping)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == [StatusManager.fileName])
    }

    @Test func stoppingADiscKeepsFinishedTitlesFinished() throws {
        let root = try folder()
        defer { try? FileManager.default.removeItem(at: root) }
        let queue = RipQueueManager(appSupportURL: root)
        for status in [RipQueueJob.Status.done, .pending] {
            try queue.add(RipQueueJob(id: status.rawValue, titleNumber: 1, baseTempPath: "/tmp", mediaType: "tvshow", jobLabel: "A",
                                      discType: "dvd", titleSizeBytes: 1, outputPath: "/tmp/a", preset: "p", encodeTitle: "A", status: status))
            try queue.markCancelled(id: status.rawValue)
        }
        #expect(try queue.read().map(\.status) == [.done, .cancelled])
    }
}
