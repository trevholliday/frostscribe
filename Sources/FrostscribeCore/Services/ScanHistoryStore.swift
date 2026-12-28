//
//  ScanHistoryStore.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/28/2026.
//

import Foundation

/// Remembers how long recent disc scans took, so the next one can show time left.
/// DVDs and Blu-rays are kept apart. UHD counts as Blu-ray, because the two look alike until the scan ends.
public struct ScanHistoryStore: Sendable {

    private static let limit = 10

    private let fileURL: URL

    // MARK: - Init

    public init(appSupportURL: URL) {
        fileURL = appSupportURL.appending(path: "scan_history.json")
    }

    /// Median of recent scans. Nil until one scan of this kind has finished.
    public func expectedSeconds(isBluray: Bool) -> Double? {
        let durations = load()[key(isBluray), default: []].sorted()
        guard !durations.isEmpty else { return nil }
        let middle = durations.count / 2
        return durations.count.isMultiple(of: 2) ? (durations[middle - 1] + durations[middle]) / 2 : durations[middle]
    }

    public func record(seconds: Double, isBluray: Bool) throws {
        guard seconds > 0 else { return }
        var history = load()
        history[key(isBluray)] = Array((history[key(isBluray), default: []] + [seconds]).suffix(Self.limit))
        try JSONEncoder().encode(history).write(to: fileURL, options: .atomic)
    }
}

// MARK: - Private

private extension ScanHistoryStore {
    func key(_ isBluray: Bool) -> String { isBluray ? "bluray" : "dvd" }

    func load() -> [String: [Double]] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        return (try? JSONDecoder().decode([String: [Double]].self, from: data)) ?? [:]
    }
}
