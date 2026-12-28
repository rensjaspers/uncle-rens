import AppIntents
import SwiftUI
import WidgetKit

struct ProtectionControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "protection-control", provider: ProtectionControlValueProvider()) { state in
            ControlWidgetToggle("Protection", isOn: state == .active || state == .notBlocking, action: SetProtectionIntent()) { isOn in
                ProtectionControlLabel(isOn: isOn, state: state)
            }
            .disabled(state == .inactive)
        }
        .displayName("Protection")
        .description("Pauses or resumes blocking. Turn protection on in the app first.")
    }
}

struct ProtectionControlLabel: View {
    let isOn: Bool
    let state: ProtectionSnapshot.State

    var body: some View {
        if isOn && state == .notBlocking {
            Label("Not blocking", systemImage: "exclamationmark.shield.fill")
        } else if isOn {
            Label("On", systemImage: "checkmark.shield.fill")
        } else if state == .inactive {
            Label("Off: open the app", systemImage: "shield.slash")
        } else {
            Label("Paused", systemImage: "pause.circle.fill")
        }
    }
}

struct ProtectionControlValueProvider: ControlValueProvider {
    let previewValue = ProtectionSnapshot.State.active

    func currentValue() async throws -> ProtectionSnapshot.State {
        guard let container = AppIdentity().openContainer() else { return .inactive }
        return ProtectionSnapshotReader(container: container).read(at: .now).state
    }
}
