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
            Text(isError ? message : "\(message). Swap in the next disc and Frostscribe will pick it up.")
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

                Button(isError ? "Try Again" : "Done", action: vm.reset)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
    }
}
