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

    private var identification: DiscIdentification? { vm.identification }

    var body: some View {
        VStack(spacing: 0) {
            DiscHeroHeader(
                title: identification?.title ?? "Ripping",
                subtitle: identification?.year ?? "",
                posterURL: identification?.posterURL,
                backdropURL: vm.backdropURLs.first ?? identification?.backdropURL
            ) {
                Pill(text: "Ripping", color: FrostTheme.frostCyan, systemImage: "opticaldisc")
            } accessory: {
                EmptyView()
            }

            VStack(alignment: .leading, spacing: 8) {
                ProgressView(value: vm.overallProgress)
                    .progressViewStyle(.linear)
                    .animation(.smooth, value: vm.overallProgress)
                HStack {
                    Text("\(Int(vm.overallProgress * 100))%")
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if let seconds = vm.ripSecondsLeft {
                        Text(TimeLeft.text(seconds))
                            .monospacedDigit()
                    }
                    Spacer()
                    if !vm.ripMessage.isEmpty {
                        Text(vm.ripMessage).lineLimit(1).truncationMode(.middle)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)

            List {
                Section("Queue") {
                    ForEach(vm.jobs) { jobRow($0) }
                }
                if let overview = vm.mediaDetails?.overview {
                    Section("About") {
                        Text(overview)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .animation(.smooth, value: vm.jobs.map(\.status))
        }
        .sheet(item: $renumbering) { job in
            RenumberEpisodeSheet(name: job.jobLabel, code: job.episode) { season, episode in
                try vm.renumber(job, season: season, episode: episode)
            }
        }
    }
}

// MARK: - Private

private extension RipProgressView {
    func jobRow(_ job: RipQueueJob) -> some View {
        HStack(spacing: 12) {
            statusIcon(job.status)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(job.episode ?? job.jobLabel).font(.body.weight(.semibold))
                if job.status == .error, let message = job.errorMessage {
                    Text(message).font(.callout).foregroundStyle(.red).lineLimit(2)
                } else {
                    Text(URL(fileURLWithPath: job.outputPath).lastPathComponent)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer()
            if job.status == .ripping {
                ProgressView(value: Double(vm.ripProgress), total: 100)
                    .frame(width: 120)
                Text("\(vm.ripProgress)%")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 40, alignment: .trailing)
            } else if job.status == .pending, EpisodeCode.parse(job.episode ?? "") != nil {
                Button("Change season and episode") { renumbering = job }
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(FrostTheme.frostCyan)
            }
        }
        .padding(.vertical, 3)
    }

    @ViewBuilder
    func statusIcon(_ status: RipQueueJob.Status) -> some View {
        switch status {
        case .pending: Image(systemName: "clock").foregroundStyle(.tertiary)
        case .ripping: Image(systemName: "opticaldisc").foregroundStyle(FrostTheme.frostCyan).symbolEffect(.pulse, options: .repeating)
        case .done: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .error: Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
        case .cancelled: Image(systemName: "slash.circle").foregroundStyle(.secondary)
        }
    }
}
