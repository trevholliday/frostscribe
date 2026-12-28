//
//  RipQueueJob+Plan.swift
//  FrostscribeCore
//
//  Created by Trevor Holliday on 12/23/2026.
//

import Foundation

extension RipQueueJob {
    public static func jobs(
        for items: [DiscPlan.Item],
        identification id: DiscIdentification,
        scan: DiscScanResult,
        config: Config,
        audioTracks: [Int]? = nil,
        isTaken: (RipQueueJob) -> Bool = { _ in false }
    ) -> [RipQueueJob] {
        let bonuses = items.filter { $0.bonus != nil }
        let items = items.filter { $0.bonus == nil }
        let tmdbType = id.tmdbId == nil ? nil : (id.isTV ? "tv" : "movie")
        let main = items.enumerated().map { index, item in
            let episode: String?
            let output: URL
            let label: String
            if id.isTV {
                let season = item.season ?? id.season
                let number = item.episode ?? id.startEpisode + index
                let code = String(format: "S%02dE%02d", season, number)
                episode = code
                label = "\(id.title) — \(code)"
                output = PathBuilder.episodePath(
                    show: id.title, year: id.year, season: season, episode: number,
                    baseDir: URL(fileURLWithPath: config.tvDir), mediaServer: config.mediaServer
                )
            } else if items.count > 1 {
                episode = nil
                label = "\(id.title) (\(id.year)) (Version \(index + 1))"
                output = PathBuilder.moviePathVersioned(
                    title: id.title, year: id.year, version: index + 1,
                    baseDir: URL(fileURLWithPath: config.moviesDir), mediaServer: config.mediaServer
                )
            } else {
                episode = nil
                label = "\(id.title) (\(id.year))"
                output = PathBuilder.moviePath(
                    title: id.title, year: id.year,
                    baseDir: URL(fileURLWithPath: config.moviesDir), mediaServer: config.mediaServer
                )
            }
            return RipQueueJob(
                titleNumber: item.title.number,
                baseTempPath: config.tempDir,
                mediaType: (id.isTV ? RipJob.MediaType.tvshow : .movie).rawValue,
                jobLabel: label,
                discType: scan.discType.rawValue,
                titleSizeBytes: item.title.sizeBytes,
                outputPath: output.path,
                preset: EncoderPreset.preset(for: scan.discType),
                encodeTitle: id.title,
                episode: episode,
                audioTracks: audioTracks,
                tmdbId: id.tmdbId,
                tmdbMediaType: tmdbType
            )
        }
        // Labels name the worker's temp folders, so two bonus features must never share one.
        var used: Set<String> = []
        return main + bonuses.map { item in
            let base = bonusName(for: item, identification: id)
            var job = bonusJob(item, name: base, identification: id, scan: scan, config: config, tmdbType: tmdbType)
            var copy = 2
            while used.contains(job.jobLabel.lowercased()) || isTaken(job) {
                job = bonusJob(item, name: "\(base) (\(copy))", identification: id, scan: scan, config: config, tmdbType: tmdbType)
                copy += 1
            }
            used.insert(job.jobLabel.lowercased())
            return job
        }
    }

    /// The catalog's or user's name. Otherwise the disc and title number, which don't clash with other discs in the season.
    public static func bonusName(for item: DiscPlan.Item, identification id: DiscIdentification) -> String {
        if let name = item.name?.trimmingCharacters(in: .whitespaces), !name.isEmpty { return PathBuilder.safeFileName(name) }
        let disc = id.label.disc.map { "Disc \($0) " } ?? ""
        return "\(disc)Bonus \(item.title.number + 1)"
    }

    private static func bonusJob(
        _ item: DiscPlan.Item, name: String, identification id: DiscIdentification,
        scan: DiscScanResult, config: Config, tmdbType: String?
    ) -> RipQueueJob {
        let season = item.season ?? id.season
        let video = id.isTV
            ? PathBuilder.episodePath(show: id.title, year: id.year, season: season, episode: 1,
                                      baseDir: URL(fileURLWithPath: config.tvDir), mediaServer: config.mediaServer)
            : PathBuilder.moviePath(title: id.title, year: id.year,
                                    baseDir: URL(fileURLWithPath: config.moviesDir), mediaServer: config.mediaServer)
        let output = PathBuilder.bonusPath(name: name, kind: item.bonus ?? .other, beside: video, mediaServer: config.mediaServer)
        let source = id.isTV ? "\(id.title) — Season \(season)" : "\(id.title) (\(id.year))"
        return RipQueueJob(
            titleNumber: item.title.number,
            baseTempPath: config.tempDir,
            mediaType: (id.isTV ? RipJob.MediaType.tvshow : .movie).rawValue,
            jobLabel: "\(source) — \(name)",
            discType: scan.discType.rawValue,
            titleSizeBytes: item.title.sizeBytes,
            outputPath: output.path,
            preset: EncoderPreset.preset(for: scan.discType),
            encodeTitle: id.title,
            episode: name,
            tmdbId: id.tmdbId,
            tmdbMediaType: tmdbType
        )
    }
}
