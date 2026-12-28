//
//  RipEpisodeViews.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/28/2026.
//

import SwiftUI
import FrostscribeCore

/// The title being ripped right now: still, description, and its own progress.
struct NowRippingCard: View {

    let job: RipQueueJob

    @Environment(RipFlowCoordinator.self) private var vm

    private var episode: TMDBClient.Episode? { vm.episode(for: job) }

    private var facts: String {
        [job.episode, episode?.airDate.flatMap(Self.airDate), episode?.runtimeMinutes.map { "\($0) min" }]
            .compactMap { $0 }.joined(separator: "  ·  ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 20) {
            StillImage(url: episode?.stillURL ?? vm.backdropURLs.dropFirst().first)
                .aspectRatio(16 / 9, contentMode: .fit)
                .containerRelativeFrame(.horizontal) { width, _ in min(300, width * 0.32) }
                .clipShape(.rect(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 6) {
                Text("Now Ripping")
                    .font(.callout.weight(.bold))
                    .foregroundStyle(FrostTheme.frostCyan)
                Text(name)
                    .font(.title.bold())
                    .lineLimit(2)
                if !facts.isEmpty {
                    Text(facts).font(.callout).foregroundStyle(.secondary)
                }
                Text(overview)
                    .font(.body)
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(3)
                Spacer(minLength: 4)
                HStack(spacing: 12) {
                    ProgressTrack(value: Double(vm.ripProgress) / 100)
                    Text("\(vm.ripProgress)%")
                        .font(.callout.weight(.semibold))
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 169, alignment: .leading)
        }
        .padding(16)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 16))
        .padding(.horizontal, 28)
    }

    private var name: String {
        if let name = episode?.name, !name.isEmpty { return name }
        return vm.identification?.isTV == true ? job.episode ?? job.jobLabel : job.encodeTitle
    }

    private var overview: String {
        if let overview = episode?.overview, !overview.isEmpty { return overview }
        return vm.identification?.isTV == true ? "" : vm.mediaDetails?.overview ?? ""
    }

    private static func airDate(_ text: String) -> String? {
        guard let date = try? Date(text, strategy: .iso8601.year().month().day()) else { return nil }
        var style = Date.FormatStyle(date: .long, time: .omitted)
        style.timeZone = .gmt
        return "Aired \(date.formatted(style))"
    }
}

/// One job on this disc. Stills start dim and light up once the episode is ripped.
struct RipJobCard: View {

    let job: RipQueueJob
    let renumber: () -> Void

    @Environment(RipFlowCoordinator.self) private var vm

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            StillImage(url: vm.episode(for: job)?.stillURL)
                .frame(width: 208, height: 117)
                .saturation(job.status == .pending ? 0.2 : 1)
                .opacity(job.status == .pending ? 0.55 : 1)
                .overlay(alignment: .bottom) {
                    if job.status == .ripping {
                        ProgressTrack(value: Double(vm.ripProgress) / 100).padding(8)
                    }
                }
                .overlay(alignment: .topTrailing) { badge.padding(8) }
                .clipShape(.rect(cornerRadius: 10))
                .overlay {
                    if job.status == .ripping {
                        RoundedRectangle(cornerRadius: 10).strokeBorder(FrostTheme.frostCyan, lineWidth: 2)
                    }
                }

            Text(vm.episode(for: job)?.name ?? job.jobLabel)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
            if job.status == .error, let message = job.errorMessage {
                Text(message).font(.caption).foregroundStyle(.red).lineLimit(2)
            } else {
                HStack(spacing: 6) {
                    Text([job.episode, statusText].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if job.status == .pending, EpisodeCode.parse(job.episode ?? "") != nil {
                        Spacer(minLength: 0)
                        Button("Change", action: renumber)
                            .buttonStyle(.borderless)
                            .font(.caption)
                            .foregroundStyle(FrostTheme.frostCyan)
                            .help("Change the season and episode")
                            .accessibilityLabel("Change season and episode")
                    }
                }
            }
        }
        .frame(width: 208)
        .animation(.smooth, value: job.status)
    }

    private var statusText: String {
        switch job.status {
        case .pending: "Up next"
        case .ripping: "Ripping"
        case .done: "Ripped"
        case .error: "Failed"
        case .cancelled: "Stopped"
        }
    }

    @ViewBuilder
    private var badge: some View {
        switch job.status {
        case .done: icon("checkmark.circle.fill", .green)
        case .error: icon("xmark.circle.fill", .red)
        case .cancelled: icon("slash.circle.fill", .gray)
        case .pending, .ripping: EmptyView()
        }
    }

    private func icon(_ name: String, _ color: Color) -> some View {
        Image(systemName: name)
            .font(.title2)
            .foregroundStyle(.white, color)
            .shadow(radius: 3)
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
    }
}

// MARK: - Pieces

struct StillImage: View {

    let url: URL?

    var body: some View {
        Color.clear
            .overlay {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.3))) { phase in
                    if let image = phase.image {
                        image.resizable().aspectRatio(contentMode: .fill).transition(.opacity)
                    } else {
                        ZStack {
                            FrostTheme.deepBlue
                            Image(systemName: "film").font(.title).foregroundStyle(FrostTheme.glacier.opacity(0.5))
                        }
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// Drawn in SwiftUI so it can fade and move with its card. ProgressView is an AppKit view and can't.
struct ProgressTrack: View {

    let value: Double

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(.white.opacity(0.2))
                .overlay(alignment: .leading) {
                    Capsule().fill(FrostTheme.frostCyan)
                        .frame(width: proxy.size.width * min(max(value, 0), 1))
                }
        }
        .frame(height: 6)
        .animation(.smooth, value: value)
        .accessibilityHidden(true)
    }
}
