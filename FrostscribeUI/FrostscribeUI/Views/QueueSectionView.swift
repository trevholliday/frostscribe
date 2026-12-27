import SwiftUI
import FrostscribeCore

struct QueueSectionView: View {
    @Environment(QueueViewModel.self) private var queueVM
    @State private var renumbering: EncodeJob?

    private static let maxVisible = 5

    var body: some View {
        VStack(alignment: .leading, spacing: FrostTheme.spacing) {
            HStack {
                Text("QUEUE")
                    .font(.caption)
                    .bold()
                    .foregroundStyle(FrostTheme.textPrimary.opacity(0.5))
                    .kerning(0.5)
                Spacer()
                if queueVM.activeCount > 0 {
                    Text("\(queueVM.activeCount) active")
                        .font(.caption)
                        .foregroundStyle(FrostTheme.teal)
                }
            }

            let activeJobs = queueVM.jobs.filter(\.isActive)
            if activeJobs.isEmpty {
                Text("Queue is empty")
                    .font(.subheadline)
                    .foregroundStyle(FrostTheme.textPrimary.opacity(0.35))
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, FrostTheme.paddingS)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(activeJobs.prefix(Self.maxVisible))) { job in
                        QueueRowView(job: job) { renumbering = $0 }
                    }
                    if activeJobs.count > Self.maxVisible {
                        Text("+ \(activeJobs.count - Self.maxVisible) more")
                            .font(.caption)
                            .foregroundStyle(FrostTheme.textPrimary.opacity(0.4))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(item: $renumbering) { job in
            RenumberEpisodeSheet(name: job.label, code: job.episode) { season, episode in
                try queueVM.renumber(job, season: season, episode: episode)
            }
        }
    }
}
