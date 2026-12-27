//
//  QueueDetailView.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI
import FrostscribeCore

struct QueueDetailView: View {

    @Environment(QueueViewModel.self) private var queueVM
    @State private var renumbering: EncodeJob?

    var body: some View {
        let jobs = Array(queueVM.jobs.filter(\.isActive).reversed())
        Group {
            if jobs.isEmpty {
                ContentUnavailableView(
                    "Nothing Encoding",
                    systemImage: "film.stack",
                    description: Text("Ripped titles show up here while they encode.")
                )
            } else {
                List(jobs) { job in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(job.title).font(.headline).lineLimit(1)
                                Text(URL(fileURLWithPath: job.output).lastPathComponent)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer()
                            Text(job.status == .encoding ? job.progress : job.status.rawValue.capitalized)
                                .monospacedDigit()
                                .foregroundStyle(job.status == .encoding ? FrostTheme.frostCyan : .secondary)
                        }
                        if job.status == .encoding {
                            ProgressView(value: job.progress.progressFraction)
                                .animation(.smooth, value: job.progress)
                        }
                        if job.status == .pending, EpisodeCode.parse(job.episode ?? "") != nil {
                            Button("Change season and episode") { renumbering = job }
                                .buttonStyle(.borderless)
                                .font(.caption)
                                .foregroundStyle(FrostTheme.frostCyan)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle("Encode Queue")
        .sheet(item: $renumbering) { job in
            RenumberEpisodeSheet(name: job.label, code: job.episode) { season, episode in
                try queueVM.renumber(job, season: season, episode: episode)
            }
        }
    }
}
