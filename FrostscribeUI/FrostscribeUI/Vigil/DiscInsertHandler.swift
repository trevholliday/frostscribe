//
//  DiscInsertHandler.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI
import FrostscribeCore

struct DiscInsertHandler: ViewModifier {

    let ripFlow: RipFlowCoordinator
    let vigil: VigilViewModel
    let navigation: NavigationCoordinator

    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: .vigilDiscInserted)) { _ in
            Task { await handleInsert() }
        }
    }
}

// MARK: - Private

private extension DiscInsertHandler {
    func handleInsert() async {
        let key = await Task.detached { await DiscVolume.waitForMount()?.identityKey }.value
        if let key, key == ripFlow.lastDiscKey {
            ripFlow.repeatDiscInserted()
            return
        }
        vigil.refresh()
        guard vigil.isWatching else {
            show()
            ripFlow.discInserted()
            return
        }
        guard let review = await vigil.autoScribe() else {
            ripFlow.lastDiscKey = key
            return
        }
        show()
        ripFlow.reset()
        ripFlow.present(scan: review.scan, identification: review.identification)
    }

    func show() {
        navigation.selectedSection = .rip
        openWindow(id: "rip-flow")
    }
}
