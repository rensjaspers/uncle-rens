public enum FilterListFailure: String, Codable, Sendable, Error, CaseIterable {
    case insecureAddress
    case unreachable
    case serverRejected
    case tooLarge
    case notText
    case notAFilterList
    case noUsableRules
    case suspiciousShrink
    case storageFailed
}
