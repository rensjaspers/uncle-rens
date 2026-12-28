import FilterListManager
import SwiftUI

extension BlockingCheck.Result {
    var title: String {
        switch self {
        case .working: String(localized: "The test address was blocked")
        case .notBlocking: String(localized: "Blocking does not work")
        case .inconclusive: String(localized: "The test did not succeed")
        case .unavailable: String(localized: "Cannot test these choices")
        }
    }

    var explanation: LocalizedStringResource {
        switch self {
        case .working: "Tested from this app, not from Safari. The test does not count in “Requests stopped today”."
        case .notBlocking: "An address on your lists was not stopped. Turn protection off and on, then test again."
        case .inconclusive: "Check your internet connection, then test again."
        case .unavailable: "Turn on ads and trackers to use this test."
        }
    }

    var symbolName: String {
        switch self {
        case .working: "checkmark.circle.fill"
        case .notBlocking: "exclamationmark.triangle.fill"
        case .inconclusive, .unavailable: "questionmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .working: .green
        case .notBlocking: .orange
        case .inconclusive, .unavailable: .gray
        }
    }
}
