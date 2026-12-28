//
//  DiscReviewView.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI
import FrostscribeCore

struct DiscReviewView: View {

    @Environment(RipFlowCoordinator.self) private var vm

    @State private var isSearching = false
    @State private var showsSkipped = false
    @State private var volume = DiscVolume.mounted()

    private var identification: DiscIdentification? { vm.identification }

    private var mainItems: [DiscPlan.Item] {
        (vm.plan?.items ?? []).filter { vm.bonusKind(for: $0) == nil && (isMain($0) || vm.selection.contains($0.id)) }
    }

    private var bonusItems: [DiscPlan.Item] {
        (vm.plan?.items ?? []).filter { vm.bonusKind(for: $0) != nil && (!vm.isPromo($0) || vm.selection.contains($0.id)) }
    }

    private var newBonusItems: [DiscPlan.Item] { bonusItems.filter { !vm.ownsBonus($0) } }

    private var otherItems: [DiscPlan.Item] {
        (vm.plan?.items ?? []).filter { item in
            guard !vm.selection.contains(item.id) else { return false }
            return vm.bonusKind(for: item) == nil ? !isMain(item) : vm.isPromo(item)
        }
    }

    private var numbers: [Int: Int] { vm.episodeNumbers }

    var body: some View {
        VStack(spacing: 0) {
            header
            libraryBanner
            if vm.isTV { episodeControls }
            titleList
            Divider()
            actionBar
        }
        .animation(.smooth, value: vm.redundantCount + vm.upgradeCount)
        .sheet(isPresented: $isSearching) {
            TitleSearchSheet(initialQuery: identification?.title ?? "", initialTV: vm.isTV)
        }
    }
}

// MARK: - Sections

private extension DiscReviewView {
    var header: some View {
        DiscHeroHeader(
            title: identification?.title.nilIfEmpty ?? "Unknown Disc",
            subtitle: subtitle,
            posterURL: identification?.posterURL,
            backdropURL: identification?.backdropURL
        ) {
            Pill(text: vm.isTV ? "TV Show" : "Movie", color: FrostTheme.frostCyan,
                 systemImage: vm.isTV ? "tv" : "film")
            confidencePill
        } accessory: {
            Button("Not right?", systemImage: "magnifyingglass") { isSearching = true }
                .controlSize(.large)
        }
    }

    var subtitle: String {
        var parts: [String] = []
        if let year = identification?.year, !year.isEmpty { parts.append(year) }
        if let label = identification?.label, let disc = label.disc { parts.append("Disc \(disc)") }
        if let scan = vm.scan { parts.append(scan.discType.displayName) }
        return parts.joined(separator: " · ")
    }

    @ViewBuilder
    var confidencePill: some View {
        switch identification?.confidence {
        case .exact:
            Pill(text: "Matched on TheDiscDB", color: .green, systemImage: "checkmark.seal.fill")
        case .likely:
            Pill(text: "Identified", color: FrostTheme.glacier, systemImage: "checkmark")
        case .guess:
            Pill(text: "Best guess — check it", color: .orange, systemImage: "questionmark.circle")
        default:
            Pill(text: "Couldn't identify", color: .orange, systemImage: "exclamationmark.triangle")
        }
    }

    @ViewBuilder
    var libraryBanner: some View {
        let discType = vm.scan?.discType ?? .unknown
        let owned = (vm.plan?.items ?? []).compactMap { vm.libraryCopy(for: $0) }
        if vm.redundantCount > 0, let copy = owned.first(where: { !$0.isWorthReplacing(with: discType) }) {
            banner(
                icon: "tray.full.fill", color: .orange,
                title: vm.redundantCount == 1 ? "Already in your library" : "\(vm.redundantCount) already in your library",
                message: "You have \(copy.resolutionLabel) copies. \(reason(for: discType)) They're unchecked. Check one to rip it anyway."
            )
        } else if vm.upgradeCount > 0, let copy = owned.first {
            banner(
                icon: "arrow.up.circle.fill", color: .green,
                title: "Upgrade available",
                message: "Your library has \(copy.resolutionLabel) copies. This \(discType.displayName) will replace them with better ones."
            )
        }
    }

    func reason(for discType: DiscType) -> String {
        switch discType {
        case .dvd: "A DVD rip won't look any better."
        case .bluray: "They're already full HD or better."
        case .uhd: "They're already 4K."
        case .unknown: "A re-rip won't improve them."
        }
    }

    func banner(icon: String, color: Color, title: String, message: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(message).font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(color.opacity(0.14))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    var episodeControls: some View {
        @Bindable var vm = vm
        return HStack(spacing: 20) {
            Stepper(value: $vm.season, in: 0...99) {
                LabeledContent("Season") { Text("\(vm.season)").monospacedDigit().fontWeight(.semibold) }
            }
            .fixedSize()

            if vm.plan?.source != .discDB {
                Stepper(value: $vm.startEpisode, in: 0...999) {
                    LabeledContent("First episode") { Text("E\(vm.startEpisode)").monospacedDigit().fontWeight(.semibold) }
                }
                .fixedSize()
            }

            Spacer()

            if vm.plan?.source == .rules, identification?.isNumberingKnown == false {
                Label("Check the first episode number", systemImage: "exclamationmark.circle")
                    .font(.callout)
                    .foregroundStyle(.orange)
            } else if vm.plan?.source == .rules, let start = identification?.catalogStartEpisode, vm.startEpisode == start {
                Label("Starts at E\(start) on TheDiscDB", systemImage: "list.number")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else if vm.plan?.source == .rules {
                Label("Continues your library", systemImage: "arrow.turn.down.right")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(.black.opacity(0.12))
    }

    var titleList: some View {
        List {
            Section {
                ForEach(mainItems) { row($0) }
            }

            if !bonusItems.isEmpty {
                Section {
                    ForEach(bonusItems) { row($0) }
                } header: {
                    bonusHeader
                }
            }

            if !otherItems.isEmpty {
                Section {
                    DisclosureGroup(isExpanded: $showsSkipped.animation(.smooth)) {
                        ForEach(otherItems) { row($0) }
                    } label: {
                        Text(skippedSummary)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .animation(.smooth, value: vm.selection)
        .animation(.smooth, value: vm.plan)
        .animation(.smooth, value: vm.libraryCopies)
    }

    var bonusHeader: some View {
        let allAdded = newBonusItems.allSatisfy { vm.selection.contains($0.id) }
        return HStack {
            Text("Bonus Features")
                .font(.headline)
                .foregroundStyle(.primary)
            Spacer()
            if !newBonusItems.isEmpty {
                Button(allAdded ? "Remove All" : "Add All") {
                    let ids = newBonusItems.map(\.id)
                    if allAdded { vm.selection.subtract(ids) } else { vm.selection.formUnion(ids) }
                }
                .buttonStyle(.borderless)
                .foregroundStyle(FrostTheme.frostCyan)
                .accessibilityLabel(allAdded ? "Remove all bonus features" : "Add all bonus features")
            }
        }
        .padding(.vertical, 4)
    }

    func row(_ item: DiscPlan.Item) -> some View {
        DiscTitleRow(
            item: item,
            isSelected: vm.selection.contains(item.id),
            number: vm.isTV ? numbers[item.id] : nil,
            name: item.name ?? numbers[item.id].flatMap { identification?.episodeNames[$0] },
            volume: volume,
            discType: vm.scan?.discType ?? .unknown,
            libraryCopy: vm.libraryCopy(for: item),
            onToggle: { vm.toggle(item) }
        )
    }

    var skippedSummary: String {
        let counts = Dictionary(grouping: otherItems, by: \.role).mapValues(\.count)
        let parts: [String] = [
            counts[.playAll].map { "\($0) Play All" },
            counts[.duplicate].map { "\($0) duplicate\($0 == 1 ? "" : "s")" },
            counts[.alternate].map { "\($0) other version\($0 == 1 ? "" : "s")" },
            counts[.extra].map { "\($0) other title\($0 == 1 ? "" : "s")" },
            counts[.episode].map { "\($0) unchecked episode\($0 == 1 ? "" : "s")" },
        ].compactMap { $0 }
        return "Also on this disc — " + parts.joined(separator: ", ")
    }

    var actionBar: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(selectionSummary)
                    .font(.headline)
                    .contentTransition(.numericText())
                if let seconds = vm.selectionSeconds {
                    Text("\(sizeSummary) · about \(TimeLeft.duration(seconds)) to rip")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if vm.selectsAudioTracks, vm.audioTracks.count > 1 { audioMenu }

            Button(action: vm.queue) {
                Text(ripButtonTitle)
                    .frame(minWidth: 140)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(vm.editingBonusID == nil ? .defaultAction : nil)
            .disabled(vm.queuedItems.isEmpty)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(.bar)
    }

    var audioMenu: some View {
        @Bindable var vm = vm
        return Menu {
            ForEach(Array(vm.audioTracks.enumerated()), id: \.offset) { index, track in
                Toggle(track.summary, isOn: Binding(
                    get: { !vm.excludedAudioTracks.contains(index + 1) },
                    set: { on in
                        if on { vm.excludedAudioTracks.remove(index + 1) } else { vm.excludedAudioTracks.insert(index + 1) }
                    }
                ))
            }
        } label: {
            let kept = vm.audioTracks.count - vm.excludedAudioTracks.count
            Label("\(kept) of \(vm.audioTracks.count) audio", systemImage: "speaker.wave.2")
        }
        .fixedSize()
    }

    var selectionSummary: String {
        let items = vm.queuedItems.filter { $0.bonus == nil }
        let bonuses = vm.queuedItems.count - items.count
        let bonusText = bonuses == 0 ? nil : "\(bonuses) bonus feature\(bonuses == 1 ? "" : "s")"
        guard !items.isEmpty else { return bonusText ?? "Nothing selected" }
        return [mainSummary(items), bonusText].compactMap { $0 }.joined(separator: " + ")
    }

    func mainSummary(_ items: [DiscPlan.Item]) -> String {
        guard vm.isTV else { return items.count == 1 ? "Main feature" : "\(items.count) titles" }
        let codes = items.compactMap { item in item.episode.map { String(format: "S%02dE%02d", item.season ?? vm.season, $0) } }
        let range = codes.count > 1 ? "\(codes.first!)–\(codes.last!.suffix(3))" : codes.first ?? ""
        return "\(items.count) episode\(items.count == 1 ? "" : "s") · \(range)"
    }

    var sizeSummary: String {
        let bytes = vm.queuedItems.map(\.title.sizeBytes).reduce(0, +)
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    var ripButtonTitle: String {
        let count = vm.queuedItems.count
        if count == 0, vm.redundantCount > 0 { return "Already in Library" }
        let bonuses = vm.queuedItems.filter { $0.bonus != nil }.count
        if bonuses > 0 { return count == 1 ? "Rip Bonus Feature" : "Rip \(count) Titles" }
        if vm.isTV { return count == 1 ? "Rip Episode" : "Rip \(count) Episodes" }
        return count > 1 ? "Rip \(count) Titles" : "Rip Movie"
    }

    func isMain(_ item: DiscPlan.Item) -> Bool {
        item.role == .episode || item.role == .feature || item.role == .alternate
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
