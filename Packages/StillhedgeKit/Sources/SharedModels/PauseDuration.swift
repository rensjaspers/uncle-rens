public enum PauseDuration: String, Codable, Sendable, CaseIterable {
    case fiveMinutes
    case fifteenMinutes
    case oneHour
    case untilResumed

    public var minutes: Int? {
        switch self {
        case .fiveMinutes: 5
        case .fifteenMinutes: 15
        case .oneHour: 60
        case .untilResumed: nil
        }
    }
}
