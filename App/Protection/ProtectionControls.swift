import SharedModels
import SwiftUI

struct ProtectionControls: View {
    @Environment(ProtectionModel.self) private var protection

    var body: some View {
        StableHeight {
            ForEach(ProtectionState.examples, id: \.self) { ProtectionButtons(state: $0) }
        } content: {
            ProtectionButtons(state: protection.state)
        }
        .controlSize(.large)
        .disabled(protection.isBusy)
    }
}

struct ProtectionButtons: View {
    @Environment(ProtectionModel.self) private var protection
    let state: ProtectionState

    var body: some View {
        switch state {
        case .off, .replacedByOtherVPN: turnOnButton
        case .paused: ButtonPair { resumeButton; turnOffButton }
        case .on: ButtonPair { pauseMenu; turnOffButton }
        default: turnOffButton
        }
    }

    private var turnOnButton: some View {
        Button { Task { await protection.enable() } } label: {
            BusyLabel(title: "Turn on protection", symbolName: "power", isBusy: protection.isBusy)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier("protection-on-button")
    }

    private var resumeButton: some View {
        Button { Task { await protection.resume() } } label: {
            BusyLabel(title: "Resume", symbolName: "play.fill", isBusy: false)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityLabel("Resume protection")
    }

    private var pauseMenu: some View {
        Menu {
            Button("5 minutes") { pause(.fiveMinutes) }
            Button("15 minutes") { pause(.fifteenMinutes) }
            Button("1 hour") { pause(.oneHour) }
        } label: {
            BusyLabel(title: "Pause", symbolName: "pause.fill", isBusy: false)
        }
        .buttonStyle(.bordered)
    }

    private var turnOffButton: some View {
        Button { Task { await protection.disable() } } label: {
            BusyLabel(title: "Turn off", symbolName: "power", isBusy: protection.isBusy)
        }
        .buttonStyle(.bordered)
    }

    private func pause(_ duration: PauseDuration) {
        Task { await protection.pause(for: duration) }
    }
}

struct ButtonPair<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { content }
            VStack(spacing: 12) { content }
        }
    }
}

struct BusyLabel: View {
    let title: LocalizedStringKey
    let symbolName: String
    let isBusy: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbolName)
                .opacity(symbolOpacity)
                .overlay { if isBusy { ProgressView().controlSize(.small) } }
                .accessibilityHidden(true)
            Text(title).fontWeight(.semibold)
        }
        .frame(maxWidth: .infinity)
    }

    private var symbolOpacity: Double {
        if isBusy { return 0 }
        return 1
    }
}
