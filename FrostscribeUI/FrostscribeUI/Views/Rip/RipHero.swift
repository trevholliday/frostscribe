//
//  RipHero.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/28/2026.
//

import SwiftUI
import FrostscribeCore

/// Slideshow of artwork with the poster, title, and a spinning disc that shows overall progress.
struct RipHero: View {

    @Environment(RipFlowCoordinator.self) private var vm

    private var details: MediaDetails? { vm.mediaDetails }

    private var facts: [String] {
        [vm.identification?.year, details?.certification, details?.runtimeFormatted,
         details.map { $0.genres.prefix(3).joined(separator: ", ") }]
            .compactMap { $0 }.filter { !$0.isEmpty }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 22) {
            PosterImage(url: vm.identification?.posterURL)
                .frame(width: 128, height: 192)
                .shadow(color: .black.opacity(0.5), radius: 16, y: 8)

            VStack(alignment: .leading, spacing: 8) {
                Text(vm.identification?.title ?? "Ripping")
                    .font(.system(size: 40, weight: .heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                if !facts.isEmpty {
                    Text(facts.joined(separator: "  ·  "))
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(2)
                }
                if let tagline = details?.tagline {
                    Text(tagline)
                        .font(.title3.italic())
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(2)
                }
            }
            .shadow(color: .black.opacity(0.6), radius: 8)

            Spacer(minLength: 12)

            DiscStatus()
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity, minHeight: 340, maxHeight: 340, alignment: .bottom)
        .background { Backdrops(urls: backdrops) }
        .clipped()
    }

    private var backdrops: [URL] {
        vm.backdropURLs.isEmpty ? [vm.identification?.backdropURL].compactMap { $0 } : vm.backdropURLs
    }
}

// MARK: - Backdrops

private struct Backdrops: View {

    let urls: [URL]

    @State private var index = 0

    var body: some View {
        ZStack {
            FrostTheme.deepBlue
            if let url = urls.isEmpty ? nil : urls[index % urls.count] {
                // A clear base keeps the photo's own size from pushing the layout around. Cropping from the bottom keeps faces in view.
                Color.clear
                    .overlay(alignment: .top) {
                        AsyncImage(url: url, transaction: Transaction(animation: .easeInOut(duration: 1))) { phase in
                            if let image = phase.image {
                                image.resizable().aspectRatio(contentMode: .fill).transition(.opacity)
                            }
                        }
                    }
                    .clipped()
                    .id(url)
                    .transition(.opacity)
            }
            LinearGradient(
                stops: [.init(color: .black.opacity(0.15), location: 0),
                        .init(color: FrostTheme.background.opacity(0.55), location: 0.55),
                        .init(color: FrostTheme.background, location: 1)],
                startPoint: .top, endPoint: .bottom
            )
        }
        .accessibilityHidden(true)
        .task(id: urls) {
            index = 0
            guard urls.count > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 1.2)) { index += 1 }
            }
        }
    }
}

// MARK: - Disc

/// Its own view, so the countdown doesn't redraw the artwork behind it every second.
private struct DiscStatus: View {

    @Environment(RipFlowCoordinator.self) private var vm

    var body: some View {
        VStack(spacing: 10) {
            DiscProgress(value: vm.overallProgress)
            Text(vm.ripSecondsLeft.map(TimeLeft.text) ?? " ")
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .shadow(color: .black.opacity(0.6), radius: 6)
        }
        .fixedSize()
    }
}

struct DiscProgress: View {

    let value: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            SpinningDisc(isSpinning: !reduceMotion)
                .padding(11)
            Circle().fill(FrostTheme.background).frame(width: 66, height: 66)
            Text("\(Int(value * 100))%")
                .font(.title2.bold())
                .monospacedDigit()
                .contentTransition(.numericText())
            Circle().stroke(.white.opacity(0.15), lineWidth: 7)
            Circle()
                .trim(from: 0, to: value)
                .stroke(FrostTheme.frostCyan, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: FrostTheme.frostCyan.opacity(0.7), radius: 6)
        }
        .frame(width: 148, height: 148)
        .animation(.smooth, value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Disc progress")
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}
