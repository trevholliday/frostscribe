//
//  TitleDetailPopover.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI
import FrostscribeCore

struct TitleDetailPopover: View {

    let title: DiscTitle

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Text("#\(title.number)")
                    .font(.callout.monospaced())
                    .foregroundStyle(FrostTheme.glacier)
                Text(title.name)
                    .font(.headline)
                    .lineLimit(2)
            }

            Divider()

            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                spec("Duration", title.duration)
                spec("Chapters", title.chapters)
                spec("Size", title.sizeFormatted)
                if let resolution = title.videoResolution { spec("Resolution", resolution) }
                if let angle = title.angle { spec("Angle", "\(angle)") }
                spec("Subtitles", "\(title.subtitleCount)")
                if let playlist = title.playlistFile { spec("Source", playlist) }
                if let segments = title.segmentsMap { spec("Segments", segments) }
            }

            if !title.audioTracks.isEmpty {
                Divider()
                Text("Audio")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(Array(title.audioTracks.enumerated()), id: \.offset) { index, track in
                    HStack(spacing: 8) {
                        Text("\(index + 1)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.tertiary)
                            .frame(width: 16, alignment: .trailing)
                        Text(track.language.isEmpty ? "Unknown" : track.language)
                        Text([track.codec, track.channels].compactMap { $0 }.joined(separator: " · "))
                            .font(.callout.monospaced())
                            .foregroundStyle(.secondary)
                        if track.isLossless { Pill(text: "Lossless", color: FrostTheme.teal) }
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 380)
    }
}

// MARK: - Private

private extension TitleDetailPopover {
    func spec(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).font(.callout.monospaced()).lineLimit(2).textSelection(.enabled)
        }
    }
}
