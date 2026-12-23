//
//  HistoryView.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI
import FrostscribeCore

struct HistoryView: View {

    @Environment(QueueViewModel.self) private var queueVM

    @State private var tab: Tab = .rips
    @State private var showsStats = false
    @State private var records: [RipRecord] = []

    var body: some View {
        List {
            switch tab {
            case .rips:
                rips
                if !records.isEmpty { Section("Rip speed") { ripRates } }
            case .encodes:
                encodes
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("History", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            ToolbarItem(placement: .primaryAction) {
                Button("Stats", systemImage: "chart.bar") { showsStats = true }
            }
        }
        .sheet(isPresented: $showsStats) {
            StatsView().frame(minWidth: 640, minHeight: 480)
        }
        .task {
            records = RipHistoryStore(appSupportURL: ConfigManager.appSupportURL).load()
                .sorted { $0.timestamp > $1.timestamp }
        }
    }
}

// MARK: - Child Types

extension HistoryView {
    enum Tab: String, CaseIterable, Identifiable {
        case rips = "Rips"
        case encodes = "Encodes"

        var id: String { rawValue }
    }
}

// MARK: - Private

private extension HistoryView {
    @ViewBuilder
    var rips: some View {
        if records.isEmpty {
            Text("No rips yet.").foregroundStyle(.secondary)
        }
        ForEach(records) { record in
            let encode = queueVM.jobs.first { $0.title == record.jobLabel }
            let encodeFailed = encode?.status == .error
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.jobLabel)
                        .font(.headline)
                        .foregroundStyle(!record.success || encodeFailed ? .red : .primary)
                        .lineLimit(1)
                    Text([record.discType.displayName,
                          ByteCountFormatter.string(fromByteCount: Int64(record.titleSizeBytes), countStyle: .file),
                          duration(record.ripDurationSeconds)].joined(separator: " · "))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(record.timestamp, style: .date)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        if !record.success {
                            Pill(text: "Rip failed", color: .red)
                        } else if encodeFailed, let encode {
                            Button { queueVM.requeue(encode) } label: { Pill(text: "Encode failed — retry", color: .red) }
                                .buttonStyle(.plain)
                        } else if encode?.status == .done {
                            Pill(text: "Encoded", color: .green)
                        } else {
                            Pill(text: "Ripped", color: FrostTheme.glacier)
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    var encodes: some View {
        let active = Set(queueVM.jobs.filter { $0.status == .pending || $0.status == .encoding }.map(\.output))
        let jobs = queueVM.jobs
            .filter { ($0.status == .done || $0.status == .error) && !active.contains($0.output) }
            .sorted { ($0.completedAt ?? $0.addedAt) > ($1.completedAt ?? $1.addedAt) }
        if jobs.isEmpty {
            Text("No encodes yet.").foregroundStyle(.secondary)
        }
        ForEach(jobs) { job in
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.label)
                        .font(.headline)
                        .foregroundStyle(job.status == .error ? .red : .primary)
                        .lineLimit(1)
                    Text(URL(fileURLWithPath: job.output).lastPathComponent)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                if job.status == .error {
                    Button("Re-encode") { queueVM.requeue(job) }
                    Button("Remove", role: .destructive) { queueVM.remove(job) }
                } else {
                    Pill(text: "Done", color: .green)
                }
            }
            .padding(.vertical, 4)
            .contextMenu {
                Button("Re-encode") { queueVM.requeue(job) }
            }
        }
    }

    @ViewBuilder
    var ripRates: some View {
        ForEach(DiscType.allCases.filter { $0 != .unknown }, id: \.self) { type in
            let timed = records.filter { $0.discType == type && $0.success && $0.ripDurationSeconds > 0 }
            if !timed.isEmpty {
                let rate = timed.map { Double($0.titleSizeBytes) / $0.ripDurationSeconds / 1_048_576 }.reduce(0, +) / Double(timed.count)
                LabeledContent(type.displayName) {
                    Text(String(format: "%.1f MB/s · %d rip%@", rate, timed.count, timed.count == 1 ? "" : "s"))
                        .monospacedDigit()
                }
            }
        }
    }

    func duration(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        return minutes < 1 ? "<1 min" : "\(minutes) min"
    }
}
