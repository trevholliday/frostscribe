import SwiftUI
import FrostscribeCore

struct RipCompleteView: View {

    let message: String
    let isError: Bool

    @Environment(RipFlowCoordinator.self) private var vm
    @State private var isEjecting = false

    var body: some View {
        RipStatusLayout(
            title: isError ? "Something Went Wrong" : "All Set",
            message: isError ? message : "\(message). Swap in the next disc and Frostscribe will pick it up.",
            showsRepeatDiscNote: vm.isRepeatDisc
        ) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundStyle(isError ? .orange : .green)
                .symbolEffect(.bounce, value: message)
        } actions: {
            Button {
                isEjecting = true
                Task {
                    await vm.ejectDisc()
                    isEjecting = false
                }
            } label: {
                Label(isEjecting ? "Ejecting…" : "Eject", systemImage: "eject")
            }
            .disabled(isEjecting)

            if vm.isRepeatDisc {
                Button("Scan Disc Now") {
                    vm.reset()
                    vm.startScan()
                }
            }
            Button(isError ? "Try Again" : "Done", action: vm.reset)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
        .animation(.smooth, value: vm.isRepeatDisc)
    }
}

/// Centered icon, title, message, and buttons. ContentUnavailableView caps its width and truncates a row of three buttons.
struct RipStatusLayout<Icon: View, Actions: View>: View {

    let title: String
    let message: String
    let showsRepeatDiscNote: Bool
    @ViewBuilder let icon: Icon
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 24) {
            icon
                .font(.system(size: 64))
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(message)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            if showsRepeatDiscNote { RepeatDiscNote() }
            HStack(spacing: 12) { actions }
                .controlSize(.large)
                .fixedSize()
        }
        .frame(maxWidth: 480)
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct RepeatDiscNote: View {
    var body: some View {
        Label("The same disc went back in, so it wasn't scanned again. Eject it, or use Scan Disc Now to rip it again.",
              systemImage: "arrow.uturn.backward.circle")
            .font(.callout)
            .foregroundStyle(.orange)
            .padding(12)
            .background(.orange.opacity(0.12), in: .rect(cornerRadius: 10))
            .transition(.opacity)
    }
}
