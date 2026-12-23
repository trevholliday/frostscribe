//
//  DiscInsertHandler.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/23/2026.
//

import SwiftUI

struct DiscInsertHandler: ViewModifier {

    let ripFlow: RipFlowCoordinator
    let vigil: VigilViewModel
    let navigation: NavigationCoordinator

    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onReceive(NotificationCenter.default.publisher(for: .vigilDiscInserted)) { _ in
            vigil.refresh()
            guard vigil.isWatching else {
                show()
                ripFlow.discInserted()
                return
            }
            Task {
                guard let review = await vigil.autoScribe() else { return }
                show()
                ripFlow.reset()
                ripFlow.present(scan: review.scan, identification: review.identification)
            }
        }
    }
}

// MARK: - Private

private extension DiscInsertHandler {
    func show() {
        navigation.selectedSection = .rip
        openWindow(id: "rip-flow")
    }
}
