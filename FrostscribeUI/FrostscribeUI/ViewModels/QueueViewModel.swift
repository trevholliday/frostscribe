import Foundation
import FrostscribeCore

@MainActor
@Observable
final class QueueViewModel {
    private(set) var jobs: [EncodeJob] = []

    var activeCount: Int { jobs.filter(\.isActive).count }

    private let queueManager: any QueueManaging
    private var pollTask: Task<Void, Never>?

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

    func refresh() {
        jobs = (try? queueManager.read()) ?? []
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
