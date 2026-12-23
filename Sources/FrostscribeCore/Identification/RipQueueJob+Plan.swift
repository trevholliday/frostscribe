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
        audioTracks: [Int]? = nil
    ) -> [RipQueueJob] {
        let tmdbType = id.tmdbId == nil ? nil : (id.isTV ? "tv" : "movie")
        return items.enumerated().map { index, item in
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
    }
}
