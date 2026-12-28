import SwiftUI

struct ProtectionAppearance {
    let title: LocalizedStringResource
    let symbolName: String
    let tint: Color

    init(state: ProtectionState) {
        switch state {
        case .on: self.init("On", "checkmark.shield.fill", .green)
        case .off: self.init("Off", "shield.slash", .gray)
        case .turningOn: self.init("Turning on", "shield", .gray)
        case .paused: self.init("Paused", "pause.circle.fill", .orange)
        case .waitingForNetwork: self.init("Waiting for a network", "wifi.slash", .gray)
        case .notFiltering, .nothingSelected, .resolverUnreachable: self = Self.makeWarning(for: state)
        case .replacedByOtherVPN: self.init("Off", "shield.slash", .orange)
        }
    }

    private static func makeWarning(for state: ProtectionState) -> ProtectionAppearance {
        if state == .resolverUnreachable {
            return ProtectionAppearance("DNS server does not answer", "exclamationmark.shield.fill", .orange)
        }
        return ProtectionAppearance("Not blocking", "exclamationmark.shield.fill", .orange)
    }

    private init(_ title: LocalizedStringResource, _ symbolName: String, _ tint: Color) {
        self.title = title
        self.symbolName = symbolName
        self.tint = tint
    }
}
