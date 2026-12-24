import SwiftUI
import FrostscribeCore

struct RipFlowView: View {

    @Environment(RipFlowCoordinator.self) private var vm
    @Environment(NavigationCoordinator.self) private var navigation

    @State private var confirmsStop = false

    var body: some View {
        @Bindable var navigation = navigation
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 280)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(FrostTheme.background.ignoresSafeArea())
                .toolbar { toolbar }
        }
        .tint(FrostTheme.frostCyan)
        .preferredColorScheme(.dark)
        .frame(minWidth: 820, idealWidth: 1040, minHeight: 560, idealHeight: 720)
        .confirmationDialog("Stop ripping?", isPresented: $confirmsStop) {
            Button("Stop and Eject", role: .destructive) {
                Task { await vm.abortRip() }
            }
        } message: {
            Text("Episodes that already finished stay in the encode queue. The disc ejects.")
        }
        .onAppear {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { notification in
            guard let window = notification.object as? NSWindow, window.title == "Frostscribe" else { return }
            NSApp.setActivationPolicy(.accessory)
        }
    }
}

// MARK: - Private

private extension RipFlowView {
    @ViewBuilder
    var detail: some View {
        switch navigation.selectedSection ?? .rip {
        case .rip: ripDetail
        case .encodeQueue: QueueDetailView()
        case .history: HistoryView()
        case .logs: LogsView()
        case .settings: NavigationStack { SettingsView() }
        }
    }

    var ripDetail: some View {
        ZStack {
            switch vm.phase {
            case .idle:
                RipIdleView().transition(.phase)
            case .scanning:
                RipScanningView().transition(.phase)
            case .review:
                DiscReviewView().transition(.phase)
            case .ripping:
                RipProgressView().transition(.phase)
            case .done(let message):
                RipCompleteView(message: message, isError: false).transition(.phase)
            case .error(let message):
                RipCompleteView(message: message, isError: true).transition(.phase)
            }
        }
        .animation(.smooth(duration: 0.35), value: vm.phase)
    }

    @ToolbarContentBuilder
    var toolbar: some ToolbarContent {
        if navigation.selectedSection == .rip, vm.canAbort {
            ToolbarItem(placement: .cancellationAction) {
                if vm.isRipping {
                    Button("Stop", systemImage: "stop.fill") { confirmsStop = true }
                } else {
                    Button("Cancel", systemImage: "xmark", action: vm.reset)
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
    }
}

private extension AnyTransition {
    static var phase: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.98)).combined(with: .offset(y: 8)),
            removal: .opacity
        )
    }
}
