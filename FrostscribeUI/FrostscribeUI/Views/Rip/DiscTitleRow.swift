//
//  DiscTitleRow.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import AppKit
import SwiftUI
import FrostscribeCore

struct DiscTitleRow: View {

    let item: DiscPlan.Item
    let isSelected: Bool
    let number: Int?
    let name: String?
    let volume: DiscVolume?
    let discType: DiscType
    let libraryCopy: LibraryCopy?
    let onToggle: () -> Void

    @Environment(RipFlowCoordinator.self) private var vm
    @FocusState private var isNaming: Bool
    @State private var showsDetail = false
    @State private var isHovering = false

    private var title: DiscTitle { item.title }
    private var bonus: BonusKind? { vm.bonusKind(for: item) }

    var body: some View {
        HStack(spacing: 12) {
            Toggle(isOn: Binding(get: { isSelected }, set: { _ in onToggle() })) {}
                .toggleStyle(.checkbox)
                .labelsHidden()

            Text(number.map { "E\($0)" } ?? "—")
                .font(.body.monospacedDigit().weight(.bold))
                .foregroundStyle(number == nil ? AnyShapeStyle(.tertiary) : AnyShapeStyle(FrostTheme.frostCyan))
                .frame(width: 44, alignment: .leading)
                .contentTransition(.numericText())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    if bonus != nil, isSelected {
                        TextField("Name", text: nameBinding, prompt: Text(vm.savedBonusName(for: item)))
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 320)
                            .focused($isNaming)
                            .onSubmit { isNaming = false }
                            .onChange(of: isNaming) { _, naming in
                                if naming { vm.editingBonusID = item.id } else if vm.editingBonusID == item.id { vm.editingBonusID = nil }
                            }
                            .onDisappear { if vm.editingBonusID == item.id { vm.editingBonusID = nil } }
                    } else {
                        Text(bonus == nil ? name ?? "Title \(title.number + 1)" : bonusTitle)
                            .font(.body.weight(.semibold))
                            .lineLimit(1)
                    }
                    if canChangeKind { saveMenu } else { roleTag }
                    libraryTag
                }
                Text(details)
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            HStack(spacing: 4) {
                if volume != nil {
                    Button("Preview in VLC", systemImage: "play.circle", action: preview)
                }
                Button("Details", systemImage: "info.circle") { showsDetail = true }
                    .popover(isPresented: $showsDetail, arrowEdge: .trailing) {
                        TitleDetailPopover(title: title)
                    }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.title3)
            .foregroundStyle(FrostTheme.glacier)
            .opacity(isHovering || showsDetail ? 1 : 0.35)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
        .onHover { isHovering = $0 }
        .opacity(isSelected ? 1 : 0.7)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Private

private extension DiscTitleRow {
    var nameBinding: Binding<String> {
        Binding(get: { vm.bonusName(for: item) }, set: { vm.setBonusName($0, for: item) })
    }

    var bonusTitle: String {
        let name = vm.bonusName(for: item)
        return name.isEmpty ? vm.savedBonusName(for: item) : name
    }

    var canChangeKind: Bool {
        isSelected && item.role != .playAll && item.role != .duplicate && (bonus != nil || item.role != .episode)
    }

    var saveMenu: some View {
        let choice = Binding<RipFlowCoordinator.SaveChoice>(
            get: { bonus.map { .bonus($0) } ?? .main },
            set: { vm.setSaveChoice($0, for: item) }
        )
        return Picker("Save as", selection: choice) {
            Text(vm.isTV ? "Episode" : "Movie").tag(RipFlowCoordinator.SaveChoice.main)
            Divider()
            ForEach(BonusKind.allCases, id: \.self) { kind in
                Text(kind.displayName).tag(RipFlowCoordinator.SaveChoice.bonus(kind))
            }
        }
        .labelsHidden()
        .fixedSize()
        .help("Choose how this is saved in your library")
    }

    @ViewBuilder
    var roleTag: some View {
        switch item.role {
        case .playAll: Pill(text: "Play All", color: .orange)
        case .duplicate: Pill(text: "Duplicate", color: .secondary)
        case .alternate: Pill(text: "Other version", color: FrostTheme.glacier)
        case .extra: Pill(text: bonus?.displayName ?? "Extra", color: .secondary)
        case .feature: Pill(text: "Main feature", color: .green)
        case .episode: EmptyView()
        }
    }

    @ViewBuilder
    var libraryTag: some View {
        if bonus != nil {
            if vm.ownsBonus(item) { Pill(text: "In library", color: .orange, systemImage: "tray.full") }
        } else if let libraryCopy {
            if libraryCopy.isWorthReplacing(with: discType) {
                Pill(text: "Upgrade · have \(libraryCopy.resolutionLabel)", color: .green, systemImage: "arrow.up")
            } else {
                Pill(text: "In library · \(libraryCopy.resolutionLabel)", color: .orange, systemImage: "tray.full")
                    .help(libraryCopy.url.path)
            }
        }
    }

    var details: String {
        var parts = [title.duration, title.sizeFormatted]
        if let resolution = title.videoResolution { parts.append(resolution) }
        if let audio = title.audioTracks.first { parts.append(audio.summary) }
        if let playlist = title.playlistFile { parts.append(playlist) }
        return parts.joined(separator: " · ")
    }

    func preview() {
        guard let path = volume?.url.path else { return }
        let vlcTitle = title.number + 1
        if discType == .dvd {
            guard let url = URL(string: "dvd://\(path)#\(vlcTitle)") else { return }
            if let vlc = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "org.videolan.vlc") {
                NSWorkspace.shared.open([url], withApplicationAt: vlc, configuration: NSWorkspace.OpenConfiguration())
            } else {
                NSWorkspace.shared.open(url)
            }
        } else {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            process.arguments = ["-n", "-a", "VLC", "--args", "--bluray-title=\(vlcTitle)", "bluray://\(path)/"]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try? process.run()
        }
    }
}
