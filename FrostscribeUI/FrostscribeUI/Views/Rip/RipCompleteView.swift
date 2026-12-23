import SwiftUI
import FrostscribeCore

struct RipCompleteView: View {

    let message: String
    let isError: Bool

    @Environment(RipFlowCoordinator.self) private var vm
    @State private var isEjecting = false

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(isError ? "Something Went Wrong" : "All Set")
            } icon: {
                Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(isError ? .orange : .green)
                    .symbolEffect(.bounce, value: message)
            }
        } description: {
            VStack(spacing: 8) {
                Text(isError ? message : "\(message). Swap in the next disc and Frostscribe will pick it up.")
                if vm.isRepeatDisc { RepeatDiscNote() }
            }
        } actions: {
            HStack {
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
            .controlSize(.large)
        }
        .animation(.smooth, value: vm.isRepeatDisc)
    }
}

struct RepeatDiscNote: View {
    var body: some View {
        Label("The same disc went back in, so it wasn't scanned again. Eject it, or use Scan Disc Now to rip it again.",
              systemImage: "arrow.uturn.backward.circle")
            .font(.callout)
            .foregroundStyle(.orange)
            .transition(.opacity)
    }
}
