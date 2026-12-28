import Foundation

public final class StatusManager: StatusManaging, Sendable {
    public enum RipperStatus: String, Codable, Sendable {
        case idle
        case ripping
        case encoding
        case error
    }

    public struct StatusFile: Codable, Sendable {
        public var status: RipperStatus
        public var updatedAt: Date
        public var currentJob: RipJob?
        public var history: [RipJob]

        public init(status: RipperStatus, updatedAt: Date, currentJob: RipJob?, history: [RipJob]) {
            self.status = status
            self.updatedAt = updatedAt
            self.currentJob = currentJob
            self.history = history
        }
    }

    public static let fileName = "rip_status.json"

    private let fileURL: URL
    private let lock = NSLock()

    public init(appSupportURL: URL) {
        self.fileURL = appSupportURL.appending(path: Self.fileName)
    }

    public func read() throws -> StatusFile {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return StatusFile(status: .idle, updatedAt: .now, currentJob: nil, history: [])
        }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder.frostscribe.decode(StatusFile.self, from: data)
    }

    public func write(status: RipperStatus, job: RipJob? = nil) throws {
        lock.lock()
        defer { lock.unlock() }
        let existing = (try? read()) ?? StatusFile(status: .idle, updatedAt: .now, currentJob: nil, history: [])
        var history = existing.history

        if status == .idle, let completed = existing.currentJob {
            history.insert(completed, at: 0)
            if history.count > 20 { history = Array(history.prefix(20)) }
        }

        let updated = StatusFile(status: status, updatedAt: .now, currentJob: job, history: history)
        let data = try JSONEncoder.frostscribe.encode(updated)
        try data.writeAtomically(to: fileURL)
    }
}
