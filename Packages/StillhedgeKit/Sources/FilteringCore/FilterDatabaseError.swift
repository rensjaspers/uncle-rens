public enum FilterDatabaseError: Error, Equatable, Sendable {
    case unreadable
    case truncated
    case invalidMagic
    case unsupportedVersion
    case checksumMismatch
    case corrupted
    case tooLarge
}
