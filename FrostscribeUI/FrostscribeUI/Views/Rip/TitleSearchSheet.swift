//
//  TitleSearchSheet.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI
import FrostscribeCore

struct TitleSearchSheet: View {

    @Environment(RipFlowCoordinator.self) private var vm
    @Environment(\.dismiss) private var dismiss

    @State private var query: String
    @State private var kind: Kind
    @State private var manualYear = ""
    @FocusState private var isQueryFocused: Bool

    init(initialQuery: String, initialTV: Bool) {
        _query = State(initialValue: initialQuery)
        _kind = State(initialValue: initialTV ? .tv : .movie)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                TextField("Search movies and TV shows", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.large)
                    .focused($isQueryFocused)
                    .onSubmit { if let first = vm.searchResults.first { choose(first) } }
                Picker("Type", selection: $kind) {
                    ForEach(Kind.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            .padding(16)

            Divider()

            results
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()

            manualEntry
        }
        .frame(width: 520, height: 560)
        .onAppear {
            isQueryFocused = true
            runSearch()
        }
        .onChange(of: query) { runSearch() }
        .onChange(of: kind) { runSearch() }
    }
}

// MARK: - Child Types

extension TitleSearchSheet {
    enum Kind: String, CaseIterable, Identifiable {
        case all, movie, tv

        var id: String { rawValue }

        var label: String {
            switch self {
            case .all: "All"
            case .movie: "Movies"
            case .tv: "TV Shows"
            }
        }
    }
}

// MARK: - Private

private extension TitleSearchSheet {
    @ViewBuilder
    var results: some View {
        if !vm.isTMDBConfigured {
            ContentUnavailableView(
                "No TMDB Key",
                systemImage: "key",
                description: Text("Add a TMDB key in Settings to search, or enter the title below.")
            )
        } else if vm.searchResults.isEmpty {
            if vm.isSearching {
                ProgressView()
            } else {
                ContentUnavailableView.search(text: query)
            }
        } else {
            List(vm.searchResults) { result in
                Button { choose(result) } label: { resultRow(result) }
                    .buttonStyle(.plain)
            }
            .listStyle(.inset)
            .overlay(alignment: .top) {
                if vm.isSearching { ProgressView().controlSize(.small).padding(6) }
            }
        }
    }

    func resultRow(_ result: TMDBClient.SearchResult) -> some View {
        HStack(spacing: 12) {
            PosterImage(url: result.posterURL)
                .frame(width: 40, height: 60)
            VStack(alignment: .leading, spacing: 3) {
                Text(result.title).font(.headline)
                Text(result.year.isEmpty ? "Unknown year" : result.year)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Pill(text: result.mediaType == .tv ? "TV" : "Movie",
                 color: result.mediaType == .tv ? FrostTheme.frostCyan : FrostTheme.glacier)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }

    var manualEntry: some View {
        HStack(spacing: 8) {
            Text("Or use")
                .foregroundStyle(.secondary)
            Text(query.isEmpty ? "a title" : "“\(query)”")
                .lineLimit(1)
            TextField("Year", text: $manualYear)
                .textFieldStyle(.roundedBorder)
                .frame(width: 64)
            Spacer()
            Button("Cancel", role: .cancel) { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button("Use as \(kind == .tv ? "TV Show" : "Movie")") {
                vm.enterManually(title: query, year: manualYear, tv: kind == .tv)
                dismiss()
            }
            .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(16)
    }

    func runSearch() {
        vm.search(query, tv: kind == .all ? nil : kind == .tv)
    }

    func choose(_ result: TMDBClient.SearchResult) {
        vm.choose(result)
        dismiss()
    }
}
