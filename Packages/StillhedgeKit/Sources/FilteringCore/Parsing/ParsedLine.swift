import SharedModels

public enum ParsedLine: Equatable, Sendable {
    case ignored
    case rules([FilterRule])
    case exclusion(FilterRule)
    case unsupported(UnsupportedRuleReason)
}
