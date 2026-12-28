import Foundation
import SharedModels

extension UnsupportedRuleReason {
    var explanation: LocalizedStringResource {
        switch self {
        case .cosmetic: "Hides page elements, which this app cannot do"
        case .urlPath: "Blocks part of a website address, not a whole domain"
        case .regularExpression: "Uses a regular expression"
        case .contextModifier: "Only applies in some situations that DNS cannot see"
        case .unknownModifier: "Uses an unknown option"
        case .redirect: "Redirects instead of blocking"
        case .tooBroad: "Would block far too much"
        case .ambiguousPattern: "Is not a clear domain"
        case .invalidHostname: "Contains an invalid domain"
        case .ipAddress: "Blocks an IP address"
        case .lineTooLong: "Is too long"
        }
    }
}
