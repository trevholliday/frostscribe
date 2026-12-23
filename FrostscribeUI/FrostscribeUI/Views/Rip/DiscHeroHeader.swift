//
//  DiscHeroHeader.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI

struct DiscHeroHeader<Badges: View, Accessory: View>: View {

    let title: String
    let subtitle: String
    let posterURL: URL?
    let backdropURL: URL?
    @ViewBuilder let badges: Badges
    @ViewBuilder let accessory: Accessory

    var body: some View {
        HStack(alignment: .bottom, spacing: 18) {
            PosterImage(url: posterURL)
                .frame(width: 92, height: 138)
                .shadow(color: .black.opacity(0.45), radius: 12, y: 6)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) { badges }
                Text(title)
                    .font(.largeTitle.bold())
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 12)
            accessory
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { backdrop }
        .clipped()
    }
}

// MARK: - Private

private extension DiscHeroHeader {
    var backdrop: some View {
        ZStack {
            AsyncImage(url: backdropURL ?? posterURL, transaction: Transaction(animation: .easeOut(duration: 0.4))) { phase in
                if let image = phase.image {
                    image.resizable().aspectRatio(contentMode: .fill).transition(.opacity)
                } else {
                    FrostTheme.deepBlue
                }
            }
            .blur(radius: 28)
            .opacity(0.55)
            LinearGradient(colors: [.clear, FrostTheme.background], startPoint: .top, endPoint: .bottom)
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

struct PosterImage: View {

    let url: URL?

    var body: some View {
        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.3))) { phase in
            if let image = phase.image {
                image.resizable().aspectRatio(contentMode: .fill).transition(.opacity)
            } else {
                ZStack {
                    FrostTheme.deepBlue
                    Image(systemName: "film")
                        .font(.title)
                        .foregroundStyle(FrostTheme.glacier.opacity(0.5))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.1)))
        .accessibilityHidden(true)
    }
}

struct Pill: View {

    let text: String
    var color: Color = FrostTheme.glacier
    var systemImage: String?

    var body: some View {
        Label {
            Text(text)
        } icon: {
            if let systemImage { Image(systemName: systemImage) }
        }
        .labelStyle(PillLabelStyle(hasIcon: systemImage != nil))
        .font(.caption.weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(color.opacity(0.16), in: Capsule())
    }
}

private struct PillLabelStyle: LabelStyle {
    let hasIcon: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            if hasIcon { configuration.icon }
            configuration.title
        }
    }
}
