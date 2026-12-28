import FilterListManager
import SwiftUI

struct BlockingCheckSection: View {
    @Environment(BlockingCheckModel.self) private var check
    @Environment(ProtectionModel.self) private var protection

    var body: some View {
        Section {
            StableHeight {
                ForEach(BlockingCheck.Result.allCases, id: \.self) { BlockingCheckResultRow(result: $0) }
                ForEach(ProtectionState.examples, id: \.self) { BlockingCheckHint(state: $0) }
            } content: {
                if let result = check.result {
                    BlockingCheckResultRow(result: result)
                } else {
                    BlockingCheckHint(state: protection.state)
                }
            }
            testButton
        }
        .onDisappear { check.clear() }
        .onChange(of: protection.state) { check.clear() }
        .onChange(of: check.result) { announceResult() }
    }

    private var testButton: some View {
        Button { Task { await check.run() } } label: {
            BusyLabel(title: "Test if it works", symbolName: "checkmark.circle", isBusy: check.isRunning)
        }
        .disabled(check.isRunning || protection.state != .on)
    }

    private func announceResult() {
        guard let result = check.result else { return }
        AccessibilityNotification.Announcement("\(result.title). \(String(localized: result.explanation))").post()
    }
}

struct BlockingCheckResultRow: View {
    let result: BlockingCheck.Result

    var body: some View {
        BlockingCheckRow(
            symbolName: result.symbolName, tint: result.tint, title: Text(result.title), detail: Text(result.explanation))
    }
}

struct BlockingCheckHint: View {
    let state: ProtectionState

    var body: some View {
        BlockingCheckRow(
            symbolName: "questionmark.circle", tint: .gray, title: Text("Does blocking work?"), detail: Text(detail))
    }

    private var detail: LocalizedStringResource {
        switch state {
        case .on: "Check it here. It takes a few seconds."
        case .paused: "Resume protection to test it."
        case .nothingSelected: "First choose something to block."
        default: "Turn on protection to test it."
        }
    }
}

struct BlockingCheckRow: View {
    let symbolName: String
    let tint: Color
    let title: Text
    let detail: Text

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbolName).font(.title2).foregroundStyle(tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title.font(.headline)
                detail.font(.subheadline).foregroundStyle(.explanation)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
