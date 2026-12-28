import Foundation

enum IntentError: Error, CustomLocalizedStringResourceConvertible {
    case unavailable
    case protectionIsOff

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .unavailable: "Settings are not available. Open the app and try again."
        case .protectionIsOff: "Protection is off. Open the app to turn it on."
        }
    }
}
