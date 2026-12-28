//
//  RipHero.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/28/2026.
//

import SwiftUI
import FrostscribeCore

/// How far the ripping page has scrolled. Only the header reads this, so scrolling doesn't redraw the rest of the page.
@MainActor
@Observable
final class HeaderScroll {

    static let expandedHeight: CGFloat = 340
    static let compactHeight: CGFloat = 132
    /// How far the poster hangs below the header.
    static let posterHang: CGFloat = 48

    private(set) var offset: CGFloat = 0

    /// 0 is the full header, 1 is the slim bar.
    var collapse: CGFloat { min(max(offset / (Self.expandedHeight - Self.compactHeight), 0), 1) }

    /// Grows past full height when the page is pulled down.
    var height: CGFloat { max(Self.expandedHeight - offset, Self.compactHeight) }

    func update(_ newOffset: CGFloat) {
        let clamped = min(max(newOffset, -160), Self.expandedHeight - Self.compactHeight)
        if clamped != offset { offset = clamped }
    }
}

/// Artwork, poster, title, and disc. Scrolling shrinks it into a slim bar that stays on screen.
struct RipHero: View {

    let scroll: HeaderScroll
    let activeName: String?

    @Environment(RipFlowCoordinator.self) private var vm
    @State private var detailsHeight: CGFloat = 0

    private var details: MediaDetails? { vm.mediaDetails }

    private var facts: [String] {
        [vm.identification?.year, details?.certification, details?.runtimeFormatted,
         details.map { $0.genres.prefix(3).joined(separator: ", ") }]
            .compactMap { $0 }.filter { !$0.isEmpty }
    }

    var body: some View {
        let t = scroll.collapse, posterWidth = blend(148, 54, t)
        HStack(alignment: .bottom, spacing: blend(22, 14, t)) {
            // Holds the poster's place. The poster itself is drawn on top, past the header's edge.
            Color.clear.frame(width: posterWidth, height: 1)

            VStack(alignment: .leading, spacing: 0) {
                Text(vm.identification?.title ?? "Ripping")
                    .font(.system(size: blend(40, 24, t), weight: .heavy))
                    .lineLimit(t > 0.5 ? 1 : 2)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                fullDetails
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { detailsHeight = $0 }
                    .opacity(fadeOut(t))
                    .frame(height: detailsHeight * (1 - t), alignment: .top)
                HeaderStatusLine(activeName: activeName)
                    .opacity(Double(max(t * 2 - 1, 0)))
                    .frame(height: 22 * t, alignment: .top)
                    .accessibilityHidden(t < 0.5)
            }
            .shadow(color: .black.opacity(0.6), radius: 8)
            .padding(.bottom, blend(0, 9, t))

            Spacer(minLength: 12)

            DiscStatus(collapse: t)
        }
        .padding(.horizontal, 28)
        .padding(.bottom, blend(22, 8, t))
        .frame(maxWidth: .infinity)
        .frame(height: scroll.height, alignment: .bottom)
        .background(alignment: .top) { Backdrops(urls: backdrops, collapse: t).clipped() }
        .overlay(alignment: .bottom) {
            Rectangle().fill(.white.opacity(0.14)).frame(height: 1)
        }
        .background { Rectangle().fill(.black).shadow(color: .black.opacity(0.45), radius: 10, y: 4) }
        .overlay(alignment: .bottomLeading) {
            PosterImage(url: vm.identification?.posterURL)
                .frame(width: posterWidth, height: posterWidth * 1.5)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                .shadow(color: .black.opacity(0.6), radius: blend(22, 9, t), y: blend(14, 5, t))
                .padding(.leading, 28)
                .offset(y: blend(HeaderScroll.posterHang, 14, t))
        }
        // Wheel and trackpad scrolling over the header still moves the page.
        .allowsHitTesting(false)
    }

    private var fullDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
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
        .padding(.top, 8)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var backdrops: [URL] {
        vm.backdropURLs.isEmpty ? [vm.identification?.backdropURL].compactMap { $0 } : vm.backdropURLs
    }
}

/// Gone by the time the header is halfway collapsed.
private func fadeOut(_ t: CGFloat) -> Double { Double(max(1 - t * 2.2, 0)) }

private func blend(_ full: CGFloat, _ compact: CGFloat, _ t: CGFloat) -> CGFloat { full + (compact - full) * t }

// MARK: - Backdrops

/// Crossfades between pictures. Each one is downloaded and decoded in the background first, so a change never shows a gap or stalls the page.
private struct Backdrops: View {

    let urls: [URL]
    let collapse: CGFloat

    /// The picture on show, with the one it replaced kept solid underneath so nothing dips through mid-fade.
    @State private var layers: [Artwork] = []

    var body: some View {
        ZStack {
            FrostTheme.deepBlue
            ForEach(layers) { artwork in
                // A clear base keeps the photo's own size from pushing the layout around. Cropping from the bottom keeps faces in view.
                Color.clear
                    .overlay(alignment: .top) {
                        Image(decorative: artwork.image, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    }
                    .clipped()
                    .transition(.opacity)
            }
            LinearGradient(
                stops: [.init(color: .black.opacity(0.15), location: 0),
                        .init(color: FrostTheme.background.opacity(0.55), location: 0.55),
                        .init(color: FrostTheme.background.opacity(0.82), location: 1)],
                startPoint: .top, endPoint: .bottom
            )
            FrostTheme.background.opacity(0.35 * Double(collapse))
        }
        .accessibilityHidden(true)
        .task(id: urls) {
            var index = 0
            while !Task.isCancelled, !urls.isEmpty {
                let next = await Artwork.load(urls[index % urls.count])
                guard !Task.isCancelled else { return }
                if let next {
                    withAnimation(.easeInOut(duration: 1.2)) { layers = layers.suffix(1) + [next] }
                    if urls.count == 1 { return }
                }
                index += 1
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }
}

private struct Artwork: Identifiable, Sendable {

    let id = UUID()
    let image: CGImage

    /// Runs off the main thread and returns pixels that are ready to draw.
    nonisolated static func load(_ url: URL) async -> Artwork? {
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1280
              ] as CFDictionary) else { return nil }
        return Artwork(image: image)
    }
}

// MARK: - Disc

/// These two are their own views, so the countdown doesn't redraw the artwork behind them every second.
private struct DiscStatus: View {

    let collapse: CGFloat

    @Environment(RipFlowCoordinator.self) private var vm

    var body: some View {
        VStack(spacing: 0) {
            DiscProgress(value: vm.overallProgress, collapse: collapse)
            Text(vm.ripSecondsLeft.map(TimeLeft.text) ?? " ")
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .shadow(color: .black.opacity(0.6), radius: 6)
                .fixedSize()
                .opacity(fadeOut(collapse))
                .frame(width: blend(148, 72, collapse), height: 28 * (1 - collapse), alignment: .bottom)
        }
    }
}

private struct HeaderStatusLine: View {

    let activeName: String?

    @Environment(RipFlowCoordinator.self) private var vm

    var body: some View {
        Text([activeName, vm.ripSecondsLeft.map(TimeLeft.text)].compactMap { $0 }.joined(separator: "  ·  "))
            .font(.callout.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.8))
            .lineLimit(1)
    }
}

struct DiscProgress: View {

    let value: Double
    var collapse: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Sized rather than scaled, because the disc is an AppKit view.
        let size = blend(148, 72, collapse), line = blend(7, 4, collapse)
        ZStack {
            SpinningDisc(isSpinning: !reduceMotion)
                .padding(blend(11, 6, collapse))
            Circle().fill(FrostTheme.background).frame(width: blend(66, 42, collapse), height: blend(66, 42, collapse))
            Text("\(Int(value * 100))%")
                .font(.system(size: blend(18, 13, collapse), weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
            Circle().stroke(.white.opacity(0.15), lineWidth: line)
            Circle()
                .trim(from: 0, to: value)
                .stroke(FrostTheme.frostCyan, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: FrostTheme.frostCyan.opacity(0.7), radius: line)
        }
        .frame(width: size, height: size)
        .animation(.smooth, value: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Disc progress")
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}
