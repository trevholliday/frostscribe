import SwiftUI
import FrostscribeCore

struct RipScanningView: View {

    @Environment(RipFlowCoordinator.self) private var vm

    var body: some View {
        VStack(spacing: 28) {
            Image(systemName: "opticaldisc")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(FrostTheme.frostCyan)
                .symbolEffect(.pulse, options: .repeating)
                .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text("Reading the disc")
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                timeLeft
            }

            VStack(alignment: .leading, spacing: 14) {
                step("Scanning titles", vm.steps.read)
                step("Checking TheDiscDB", vm.steps.fingerprint)
                step("Identifying", vm.steps.lookup)
            }
            .padding(20)
            .frame(width: 360, alignment: .leading)
            .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .animation(.smooth, value: vm.steps)

            Text(vm.scanMessage.isEmpty ? " " : vm.scanMessage)
                .font(.callout.monospaced())
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 440)
                .contentTransition(.opacity)
                .animation(.easeOut(duration: 0.2), value: vm.scanMessage)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Private

private extension RipScanningView {
    var titlesAreRead: Bool {
        if case .done = vm.steps.read { true } else { false }
    }

    var timeLeft: some View {
        TimelineView(.periodic(from: vm.scanStartedAt ?? .now, by: 1)) { context in
            let elapsed = context.date.timeIntervalSince(vm.scanStartedAt ?? context.date)
            Text(titlesAreRead ? "Almost done" : TimeLeft.scanText(elapsed: elapsed, expected: vm.expectedScanSeconds))
                .font(.title3)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }

    func step(_ title: String, _ state: RipFlowCoordinator.StepState) -> some View {
        HStack(spacing: 12) {
            ZStack {
                switch state {
                case .waiting:
                    Image(systemName: "circle.dotted").foregroundStyle(.tertiary).transition(.opacity)
                case .working:
                    Spinner().transition(.opacity)
                case .done:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).transition(.opacity)
                case .missed:
                    Image(systemName: "minus.circle").foregroundStyle(.secondary).transition(.opacity)
                }
            }
            .frame(width: 20, height: 20)

            Text(title)
                .foregroundStyle(state == .waiting ? .secondary : .primary)
                .fixedSize()

            Spacer()

            if case .done(let detail) = state {
                Text(detail).foregroundStyle(.secondary).lineLimit(1).transition(.opacity)
            } else if case .missed(let detail) = state {
                Text(detail).foregroundStyle(.tertiary).lineLimit(1).transition(.opacity)
            }
        }
        .font(.body)
        .accessibilityElement(children: .combine)
    }
}

/// Drawn in SwiftUI because ProgressView is an AppKit view here, and it slides into place when it appears mid-animation.
private struct Spinner: View {
    var body: some View {
        TimelineView(.animation) { context in
            let turn = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.9) / 0.9
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(FrostTheme.frostCyan, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(turn * 360))
        }
        .frame(width: 14, height: 14)
        .accessibilityLabel("In progress")
    }
}
