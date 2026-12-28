//
//  TimeLeft.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/28/2026.
//

import Foundation

public enum TimeLeft {

    /// Seconds left across a batch of rips. `estimates` holds the expected seconds for each job id.
    /// The active rip's own pace counts for more as it gets further along, and carries over to the rips behind it.
    public static func seconds(
        for jobs: [RipQueueJob], estimates: [String: Double], activeProgress: Int, now: Date = .now
    ) -> Double? {
        let active = jobs.filter(\.isActive)
        guard !active.isEmpty, active.allSatisfy({ estimates[$0.id] != nil }) else { return nil }

        var pace = 1.0
        var total = 0.0
        if let job = active.first(where: { $0.status == .ripping }), let expected = estimates[job.id], expected > 0 {
            let elapsed = job.startedAt.map { now.timeIntervalSince($0) } ?? 0
            // Right after a rip starts, the reported progress can still belong to the one before it.
            let progress = elapsed < 15 ? 0 : min(max(Double(activeProgress) / 100, 0), 1)
            if progress >= 0.1 {
                let blended = expected * (1 - progress) + elapsed / progress * progress
                pace = min(max(blended / expected, 0.5), 3)
            }
            total += expected * pace * (1 - progress)
        }
        for job in active where job.status == .pending { total += (estimates[job.id] ?? 0) * pace }
        return total
    }

    /// "About 40 sec left", "About 12 min left", "About 1 hr 5 min left"
    public static func text(_ seconds: Double) -> String {
        seconds < 5 ? "Almost done" : "About \(duration(seconds)) left"
    }

    /// "40 sec", "12 min", "1 hr 5 min", rounded up
    public static func duration(_ seconds: Double) -> String {
        if seconds <= 50 { return "\(max(Int((seconds / 10).rounded(.up)), 1) * 10) sec" }
        let minutes = Int((seconds / 60).rounded(.up))
        if minutes < 60 { return "\(minutes) min" }
        let rest = minutes % 60
        return rest == 0 ? "\(minutes / 60) hr" : "\(minutes / 60) hr \(rest) min"
    }

    public static func scanText(elapsed: Double, expected: Double?) -> String {
        guard let expected else {
            let whole = max(Int(elapsed), 0)
            return "\(whole / 60):\(String(format: "%02d", whole % 60)) so far"
        }
        let left = expected - elapsed
        return left > -15 ? text(max(left, 0)) : "Taking longer than usual"
    }
}
