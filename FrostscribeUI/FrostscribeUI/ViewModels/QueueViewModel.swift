import Foundation
import FrostscribeCore

@MainActor
@Observable
final class QueueViewModel {
    private(set) var jobs: [EncodeJob] = []

    var activeCount: Int { jobs.filter(\.isActive).count }

    private let queueManager: any QueueManaging
    private var pollTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var refreshAgain = false

    init(queueManager: any QueueManaging) {
        self.queueManager = queueManager
    }

    func startPolling() {
        guard pollTask == nil else { return }
        refresh()
        pollTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                refresh()
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Reads in the background. The file holds every past job and changes with each bit of encode progress.
    func refresh() {
        refreshAgain = refreshTask != nil
        guard refreshTask == nil else { return }
        let manager = queueManager
        refreshTask = Task {
            repeat {
                refreshAgain = false
                let latest = await Task.detached { (try? manager.read()) ?? [] }.value
                if latest != jobs { jobs = latest }
            } while refreshAgain
            refreshTask = nil
        }
    }

    func remove(_ job: EncodeJob) {
        try? queueManager.remove(id: job.id)
        refresh()
    }

    func renumber(_ job: EncodeJob, season: Int, episode: Int) throws {
        try queueManager.renumber(id: job.id, season: season, episode: episode)
        refresh()
    }

    func requeue(_ job: EncodeJob) {
        do {
            try queueManager.add(
                input: URL(fileURLWithPath: job.input),
                output: URL(fileURLWithPath: job.output),
                preset: job.preset,
                discType: job.discType,
                title: job.title,
                episode: job.episode,
                audioTracks: job.audioTracks
            )
            refresh()
        } catch {}
    }
}
