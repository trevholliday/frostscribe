import Foundation

public protocol RipQueueManaging: Sendable {
    func read() throws -> [RipQueueJob]
    func add(_ job: RipQueueJob) throws
    func markCancelled(id: String) throws
    /// Pending jobs only. A rip that has started is already writing into its folder.
    func renumber(id: String, season: Int, episode: Int) throws
}
