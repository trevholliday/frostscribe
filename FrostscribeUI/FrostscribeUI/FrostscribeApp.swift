import SwiftUI
import FrostscribeCore

@main
struct FrostscribeApp: App {
    @State private var statusVM = StatusViewModel(
        statusManager: StatusManager(appSupportURL: ConfigManager.appSupportURL)
    )
    @State private var queueVM = QueueViewModel(
        queueManager: QueueManager(appSupportURL: ConfigManager.appSupportURL)
    )
    @State private var vigilVM = VigilViewModel()
    @State private var ripFlow = RipFlowCoordinator()
    @State private var navCoordinator = NavigationCoordinator()
    @State private var watcher = AppSupportWatcher()
    @State private var discWatcher = VigilWatcher()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environment(statusVM)
                .environment(queueVM)
                .environment(vigilVM)
                .environment(ripFlow)
                .environment(navCoordinator)
        } label: {
            MenuBarIcon(status: statusVM.file.status)
                .modifier(DiscInsertHandler(ripFlow: ripFlow, vigil: vigilVM, navigation: navCoordinator))
                .onAppear {
                    statusVM.startPolling()
                    queueVM.startPolling()
                    vigilVM.refresh()
                    ripFlow.resumeIfRipping()
                    discWatcher.start()
                    watcher.onStatusChange = { statusVM.refresh() }
                    watcher.onQueueChange  = { queueVM.refresh() }
                    watcher.start()
                }
        }
        .menuBarExtraStyle(.window)

        Window("Frostscribe", id: "rip-flow") {
            RipFlowView()
                .environment(statusVM)
                .environment(queueVM)
                .environment(vigilVM)
                .environment(ripFlow)
                .environment(navCoordinator)
        }
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified(showsTitle: false))
    }
}
