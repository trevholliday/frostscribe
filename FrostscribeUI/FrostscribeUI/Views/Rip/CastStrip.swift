//
//  CastStrip.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/28/2026.
//

import SwiftUI
import FrostscribeCore

struct CastStrip: View {

    let title: String
    let cast: [MediaDetails.CastMember]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            RipSectionTitle(title)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 18) {
                    ForEach(Array(cast.enumerated()), id: \.offset) { _, member in
                        person(member).edgeMorph()
                    }
                }
                .padding(.horizontal, 28)
            }
            .scrollIndicators(.never)
        }
    }

    private func person(_ member: MediaDetails.CastMember) -> some View {
        VStack(spacing: 4) {
            photo(member)
                .frame(width: 92, height: 92)
                .clipShape(Circle())
                .overlay { Circle().strokeBorder(.white.opacity(0.15)) }
                .padding(.bottom, 4)
            Text(member.name)
                .font(.callout.weight(.semibold))
                .lineLimit(2)
            if !member.character.isEmpty {
                Text(member.character)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .multilineTextAlignment(.center)
        .frame(width: 108)
        .accessibilityElement(children: .combine)
    }

    private func photo(_ member: MediaDetails.CastMember) -> some View {
        AsyncImage(url: member.photoURL, transaction: Transaction(animation: .easeOut(duration: 0.3))) { phase in
            if let image = phase.image {
                image.resizable().aspectRatio(contentMode: .fill).transition(.opacity)
            } else {
                ZStack {
                    FrostTheme.deepBlue
                    Text(member.name.split(separator: " ").compactMap(\.first).prefix(2).map(String.init).joined())
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(FrostTheme.glacier.opacity(0.7))
                }
            }
        }
        // Faces sit near the top of these portraits.
        .frame(width: 92, height: 92, alignment: .top)
        .accessibilityHidden(true)
    }
}

struct RipSectionTitle: View {

    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.title2.bold())
            .padding(.horizontal, 28)
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// Shrinks and fades items as they slide off either end of a horizontal strip.
    func edgeMorph() -> some View {
        scrollTransition(axis: .horizontal) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.35)
                .scaleEffect(phase.isIdentity ? 1 : 0.86)
        }
    }
}
