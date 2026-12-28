public enum QueryOutcome: String, Codable, Sendable, CaseIterable {
    case allowed
    case blocked
    case failed
}
