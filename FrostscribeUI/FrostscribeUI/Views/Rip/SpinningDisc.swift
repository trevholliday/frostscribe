//
//  SpinningDisc.swift
//  FrostscribeUI
//
//  Created by Trevor Holliday on 12/28/2026.
//

import SwiftUI

/// The shiny disc. Core Animation turns it outside the app's process, so a rip that lasts an hour costs no CPU here.
struct SpinningDisc: NSViewRepresentable {

    let isSpinning: Bool

    func makeNSView(context: Context) -> DiscView { DiscView() }

    func updateNSView(_ view: DiscView, context: Context) { view.isSpinning = isSpinning }

    final class DiscView: NSView {

        var isSpinning = false { didSet { if oldValue != isSpinning { updateSpin() } } }

        private let gradient = CAGradientLayer()

        // MARK: - Init

        init() {
            super.init(frame: .zero)
            wantsLayer = true
            gradient.type = .conic
            gradient.startPoint = CGPoint(x: 0.5, y: 0.5)
            gradient.endPoint = CGPoint(x: 0.5, y: 0)
            gradient.colors = [
                NSColor.white.withAlphaComponent(0.9), .systemCyan.withAlphaComponent(0.7), .systemPurple.withAlphaComponent(0.6),
                .white.withAlphaComponent(0.85), .systemMint.withAlphaComponent(0.7), .systemBlue.withAlphaComponent(0.6),
                .systemPink.withAlphaComponent(0.5), .white.withAlphaComponent(0.9)
            ].map(\.cgColor)
            gradient.borderColor = NSColor.white.withAlphaComponent(0.35).cgColor
            gradient.borderWidth = 1
            gradient.masksToBounds = true
            layer?.addSublayer(gradient)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            gradient.bounds = bounds
            gradient.position = CGPoint(x: bounds.midX, y: bounds.midY)
            gradient.cornerRadius = bounds.width / 2
            CATransaction.commit()
        }

        // Core Animation drops running animations when a view leaves its window.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            updateSpin()
        }

        private func updateSpin() {
            gradient.removeAnimation(forKey: "spin")
            guard isSpinning, window != nil else { return }
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = -2 * Double.pi
            spin.duration = 5
            spin.repeatCount = .infinity
            spin.isRemovedOnCompletion = false
            gradient.add(spin, forKey: "spin")
        }
    }
}
