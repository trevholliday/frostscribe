import SwiftUI

struct RipIdleView: View {

    @Environment(RipFlowCoordinator.self) private var vm
    @Environment(VigilViewModel.self) private var vigil

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("Insert a Disc")
            } icon: {
                Image(systemName: "opticaldisc")
                    .foregroundStyle(FrostTheme.frostCyan)
                    .symbolEffect(.pulse, options: .repeating)
            }
        } description: {
            VStack(spacing: 8) {
                Text(vigil.isWatching
                     ? "AutoScribe is on. Frostscribe will identify and rip it on its own."
                     : "Frostscribe starts reading as soon as a disc is in the drive.")
                if vm.isRepeatDisc { RepeatDiscNote() }
            }
        } actions: {
            Button("Scan Disc Now", action: vm.startScan)
                .controlSize(.large)
        }
    }
}
