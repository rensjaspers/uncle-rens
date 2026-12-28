import SharedModels
import SwiftUI

extension QueryOutcome {
    var title: LocalizedStringResource {
        switch self {
        case .allowed: "Allowed"
        case .blocked: "Blocked"
        case .failed: "No answer"
        }
    }

    var symbolName: String {
        switch self {
        case .allowed: "checkmark.circle"
        case .blocked: "nosign"
        case .failed: "exclamationmark.triangle"
        }
    }

    var tint: Color {
        switch self {
        case .allowed: .secondary
        case .blocked: .red
        case .failed: .orange
        }
    }
}
