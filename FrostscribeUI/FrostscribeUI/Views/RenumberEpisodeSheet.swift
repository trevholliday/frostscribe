//
//  RenumberEpisodeSheet.swift
//  FrostscribeUI
//

import SwiftUI
import FrostscribeCore

struct RenumberEpisodeSheet: View {
    let name: String
    @State private var season: Int
    @State private var episode: Int
    @State private var errorMessage: String?
    let onUpdate: (Int, Int) throws -> Void

    @Environment(\.dismiss) private var dismiss

    init(name: String, code: String?, onUpdate: @escaping (Int, Int) throws -> Void) {
        let (season, episode) = EpisodeCode.parse(code ?? "") ?? (1, 1)
        self.name = name
        _season = State(initialValue: season)
        _episode = State(initialValue: episode)
        self.onUpdate = onUpdate
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Season and episode")
                .font(.headline)
            Text(name)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Stepper(value: $season, in: 0...99) {
                LabeledContent("Season") {
                    Text("\(season)").monospacedDigit().fontWeight(.semibold)
                }
            }
            Stepper(value: $episode, in: 0...999) {
                LabeledContent("Episode") {
                    Text("\(episode)").monospacedDigit().fontWeight(.semibold)
                }
            }
            Text(errorMessage ?? "The file is saved with this season and episode.")
                .font(.caption)
                .foregroundStyle(errorMessage == nil ? Color.secondary : Color.red)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Update") {
                    do {
                        try onUpdate(season, episode)
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}
