import SwiftUI

struct RipIdleView: View {

    @Environment(RipFlowCoordinator.self) private var vm
    @Environment(VigilViewModel.self) private var vigil

    var body: some View {
        RipStatusLayout(
            title: "Insert a Disc",
            message: vigil.isWatching
                ? "AutoScribe is on. Frostscribe will identify and rip it on its own."
                : "Frostscribe starts reading as soon as a disc is in the drive.",
            showsRepeatDiscNote: vm.isRepeatDisc
        ) {
            Image(systemName: "opticaldisc")
                .foregroundStyle(FrostTheme.frostCyan)
                .symbolEffect(.pulse, options: .repeating)
        } actions: {
            Button("Scan Disc Now", action: vm.startScan)
        }
        .animation(.smooth, value: vm.isRepeatDisc)
    }
}
