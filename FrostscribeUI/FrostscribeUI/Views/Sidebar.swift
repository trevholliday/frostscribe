//
//  Sidebar.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI

struct Sidebar: View {

    @Environment(NavigationCoordinator.self) private var navigation
    @Environment(RipFlowCoordinator.self) private var ripFlow
    @Environment(QueueViewModel.self) private var queueVM

    var body: some View {
        @Bindable var navigation = navigation
        List(selection: $navigation.selectedSection) {
            Section {
                row(.rip)
                row(.encodeQueue, badge: queueVM.activeCount)
                row(.history)
            }
            Section("App") {
                row(.logs)
                row(.settings)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            if ripFlow.isRipping, navigation.selectedSection != .rip {
                nowRipping
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.smooth, value: ripFlow.isRipping)
    }
}

// MARK: - Private

private extension Sidebar {
    func row(_ section: AppSection, badge: Int = 0) -> some View {
        Label(section.label, systemImage: section.icon)
            .badge(badge)
            .tag(section)
    }

    var nowRipping: some View {
        Button {
            navigation.selectedSection = .rip
        } label: {
            HStack(spacing: 10) {
                PosterImage(url: ripFlow.identification?.posterURL)
                    .frame(width: 30, height: 45)
                VStack(alignment: .leading, spacing: 4) {
                    Text(ripFlow.identification?.title ?? "Ripping")
                        .font(.callout.weight(.semibold))
                        .lineLimit(1)
                    ProgressView(value: ripFlow.overallProgress)
                        .controlSize(.small)
                }
            }
            .padding(10)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(10)
    }
}
