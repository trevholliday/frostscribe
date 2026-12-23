import SwiftUI

struct RipScanningView: View {

    @Environment(RipFlowCoordinator.self) private var vm

    var body: some View {
        VStack(spacing: 28) {
            Image(systemName: "opticaldisc")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(FrostTheme.frostCyan)
                .symbolEffect(.pulse, options: .repeating)
                .accessibilityHidden(true)

            Text("Reading the disc")
                .font(.title.bold())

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
    func step(_ title: String, _ state: RipFlowCoordinator.StepState) -> some View {
        HStack(spacing: 12) {
            Group {
                switch state {
                case .waiting:
                    Image(systemName: "circle.dotted").foregroundStyle(.tertiary)
                case .working:
                    ProgressView().controlSize(.small)
                case .done:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                case .missed:
                    Image(systemName: "minus.circle").foregroundStyle(.secondary)
                }
            }
            .frame(width: 20)
            .transition(.scale.combined(with: .opacity))

            Text(title)
                .foregroundStyle(state == .waiting ? .secondary : .primary)

            Spacer()

            if case .done(let detail) = state {
                Text(detail).foregroundStyle(.secondary).lineLimit(1)
            } else if case .missed(let detail) = state {
                Text(detail).foregroundStyle(.tertiary).lineLimit(1)
            }
        }
        .font(.body)
    }
}
