import Foundation

// @unchecked Sendable is intentional: NSLock below serializes all file operations,
// preventing TOCTOU races between the CLI and the worker daemon.
public final class QueueManager: QueueManaging, @unchecked Sendable {
    private struct QueueFile: Codable {
        var jobs: [EncodeJob]
    }

    private let lock = NSLock()
    private let fileURL: URL
    private var cache = FileCache<[EncodeJob]>()

    public init(appSupportURL: URL) {
        self.fileURL = appSupportURL.appending(path: "queue.json")
    }

    public func read() throws -> [EncodeJob] {
        try lock.withLock {
            try _read()
        }
    }

    public func activeJobs() throws -> [EncodeJob] {
        try read().filter(\.isActive)
    }

    public func add(
        input: URL,
        output: URL,
        preset: String,
        discType: String,
        title: String,
        episode: String? = nil,
        audioTracks: [Int]? = nil
    ) throws {
        try lock.withLock {
            var jobs = (try? _read()) ?? []
            let job = EncodeJob(
                title: title,
                episode: episode,
                input: input.path,
                output: output.path,
                preset: preset,
                discType: discType,
                audioTracks: audioTracks
            )
            jobs.append(job)
            try _write(jobs)
        }
    }

    public func updateProgress(id: String, progress: String) throws {
        try lock.withLock {
            var jobs = try _read()
            guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
            jobs[index].progress = progress
            try _write(jobs)
        }
    }

    public func updateStatus(
        id: String,
        status: EncodeJob.Status,
        progress: String? = nil,
        completedAt: Date? = nil
    ) throws {
        try lock.withLock {
            var jobs = try _read()
            guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
            jobs[index].status = status
            if let progress { jobs[index].progress = progress }
            if let completedAt { jobs[index].completedAt = completedAt }
            try _write(jobs)
        }
    }

    public func remove(id: String) throws {
        try lock.withLock {
            var jobs = try _read()
            jobs.removeAll { $0.id == id }
            try _write(jobs)
        }
    }

    public func renumber(id: String, season: Int, episode: Int) throws {
        try lock.withLock {
            var jobs = try _read()
            guard let index = jobs.firstIndex(where: { $0.id == id }),
                  jobs[index].status == .pending else { throw RenumberError.notPending }
            let code = EpisodeCode.formatted(season: season, episode: episode)
            let output = EpisodeCode.retargetedPath(jobs[index].output, season: season, episode: episode)
            let rips = try RipQueueManager(appSupportURL: fileURL.deletingLastPathComponent()).read()
            try RenumberError.check(
                output, replacing: jobs[index].output, code: code,
                otherOutputs: jobs.filter { $0.isActive && $0.id != id }.map(\.output)
                    + rips.filter(\.isActive).map(\.outputPath)
            )
            jobs[index].episode = code
            jobs[index].output = output
            try _write(jobs)
        }
    }

    private func _read() throws -> [EncodeJob] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }
        return try cache.read(fileURL) { try JSONDecoder.frostscribe.decode(QueueFile.self, from: $0).jobs }
    }

    private func _write(_ jobs: [EncodeJob]) throws {
        let file = QueueFile(jobs: jobs)
        let data = try JSONEncoder.frostscribe.encode(file)
        cache.clear()
        try data.writeAtomically(to: fileURL)
    }
}
