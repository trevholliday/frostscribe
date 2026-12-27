import Foundation
import FrostscribeCore

@MainActor
@Observable
final class VigilViewModel {

    private(set) var isWatching = false
    private(set) var isWorking = false

    func refresh() {
        isWatching = !((try? ConfigManager().load())?.vigilMode ?? true)
    }

    func autoScribe() async -> Review? {
        guard !isWorking, let config = try? ConfigManager().load() else { return nil }
        let queue = RipQueueManager(appSupportURL: ConfigManager.appSupportURL)
        guard !((try? queue.read().contains(where: \.isActive)) ?? false) else { return nil }
        isWorking = true
        defer { isWorking = false }

        let hook = HookRunner(command: config.eventHook)
        let identifier = DiscIdentifier(
            tmdb: TMDBClient(apiKey: config.tmdbApiKey), config: config,
            queuedJobs: { (try? queue.read()) ?? [] }
        )
        let fingerprintTask = Task.detached { await identifier.fingerprint() }
        guard let scan = try? await MakeMKVRunner(binPath: config.makemkvBin).scan(), !scan.titles.isEmpty else {
            fingerprintTask.cancel()
            return nil
        }
        var id = await identifier.identify(scan: scan, fingerprint: await fingerprintTask.value)
        let copies = await Library.copies(of: id, season: id.season, config: config)
        var plan = DiscPlanner.plan(
            titles: scan.titles, discType: scan.discType, isTV: id.isTV,
            season: id.season, startEpisode: id.startEpisode, match: id.discDBMatch
        )
        if id.isTV, plan.source == .rules, id.catalogStartEpisode == nil,
           let start = Library.alignedStart(of: plan.wanted.map(\.title), in: copies) {
            id.startEpisode = start
            id.isNumberingKnown = true
            plan = DiscPlanner.plan(titles: scan.titles, discType: scan.discType, isTV: true,
                                    season: id.season, startEpisode: start, match: nil)
        }
        let fresh = plan.wanted.filter { item in
            Library.copy(of: item, isTV: id.isTV, in: copies)?.isWorthReplacing(with: scan.discType) ?? true
        }

        let confident = id.confidence == .exact || (id.confidence == .likely && (!id.isTV || id.isNumberingKnown))
        if confident, !plan.wanted.isEmpty, fresh.isEmpty {
            hook.fire(event: "vigil_already_owned", title: "Already in your library: \(id.title)",
                      body: "Nothing on this disc beats what you have, so AutoScribe skipped it.")
            Task.detached { _ = DiscEjector().eject() }
            return nil
        }
        guard confident, !fresh.isEmpty else {
            hook.fire(event: "vigil_needs_review", title: "Check this disc: \(id.title)",
                      body: "AutoScribe wasn't sure what's on it. Review it in Frostscribe.")
            return Review(scan: scan, identification: id)
        }

        let jobs = RipQueueJob.jobs(for: fresh, identification: id, scan: scan, config: config)
        do {
            for job in jobs { try queue.add(job) }
        } catch {
            hook.fire(event: "rip_failed", title: "Rip Failed", body: id.title)
            return nil
        }
        Worker.kick()
        let what = id.isTV ? "\(jobs.count) episode\(jobs.count == 1 ? "" : "s")" : id.title
        hook.fire(event: "ripping_started", title: "Ripping \(id.title)", body: "AutoScribe queued \(what).")
        return nil
    }
}

// MARK: - Child Types

extension VigilViewModel {
    struct Review {
        var scan: DiscScanResult
        var identification: DiscIdentification
    }
}
