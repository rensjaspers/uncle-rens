public enum UnsupportedRuleReason: String, Codable, Sendable, CaseIterable, Error {
    case cosmetic
    case urlPath
    case regularExpression
    case contextModifier
    case unknownModifier
    case redirect
    case tooBroad
    case ambiguousPattern
    case invalidHostname
    case ipAddress
    case lineTooLong
}
