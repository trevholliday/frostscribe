//
//  RipProgressView.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI
import FrostscribeCore

struct RipProgressView: View {

    @Environment(RipFlowCoordinator.self) private var vm
    @State private var renumbering: RipQueueJob?
    @State private var scroll = HeaderScroll()

    private var active: RipQueueJob? {
        vm.jobs.first { $0.status == .ripping } ?? vm.jobs.first { $0.status == .pending }
    }

    private var activeName: String? {
        guard let active else { return nil }
        if let name = vm.episode(for: active)?.name, !name.isEmpty { return name }
        return active.episode
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                Color.clear
                    .frame(height: HeaderScroll.expandedHeight + HeaderScroll.posterHang - 8)
                    .onGeometryChange(for: CGFloat.self) { -$0.frame(in: .scrollView(axis: .vertical)).minY } action: {
                        scroll.update($0)
                    }

                if let active {
                    NowRippingCard(job: active)
                        .scrollTransition(axis: .vertical) { content, phase in
                            content.opacity(phase.isIdentity ? 1 : 0.3).scaleEffect(phase.isIdentity ? 1 : 0.94)
                        }
                        .id(active.id)
                        .transition(.opacity)
                }

                if vm.jobs.count > 1 { discStrip }

                if let guests = active.flatMap(vm.episode)?.guestStars, !guests.isEmpty {
                    CastStrip(title: "Guest Stars in This Episode", cast: guests)
                }
                if let cast = vm.mediaDetails?.cast, !cast.isEmpty {
                    CastStrip(title: "Cast", cast: cast)
                }
                if vm.identification?.isTV == true, let overview = vm.mediaDetails?.overview {
                    about(overview)
                }

                RipMessage()
            }
            .padding(.bottom, 24)
            .animation(.smooth, value: active?.id)
        }
        .contentMargins(.top, HeaderScroll.compactHeight, for: .scrollIndicators)
        .overlay(alignment: .top) { RipHero(scroll: scroll, activeName: activeName) }
        .ignoresSafeArea(edges: .top)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .sheet(item: $renumbering) { job in
            RenumberEpisodeSheet(name: job.jobLabel, code: job.episode) { season, episode in
                try vm.renumber(job, season: season, episode: episode)
            }
        }
    }
}

private struct RipMessage: View {

    @Environment(RipFlowCoordinator.self) private var vm

    var body: some View {
        Text(vm.ripMessage.isEmpty ? " " : vm.ripMessage)
            .font(.caption.monospaced())
            .foregroundStyle(.tertiary)
            .lineLimit(1)
            .truncationMode(.middle)
            .padding(.horizontal, 28)
    }
}

// MARK: - Private

private extension RipProgressView {
    var discStrip: some View {
        VStack(alignment: .leading, spacing: 12) {
            RipSectionTitle("On This Disc")
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(vm.jobs) { job in
                        RipJobCard(job: job) { renumbering = job }
                            .edgeMorph()
                    }
                }
                .padding(.horizontal, 28)
            }
            .scrollIndicators(.never)
        }
    }

    func about(_ overview: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            RipSectionTitle("About the Show")
            Text(overview)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 720, alignment: .leading)
                .padding(.horizontal, 28)
        }
    }
}
