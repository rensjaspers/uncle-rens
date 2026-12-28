public struct DailyStatistics: Codable, Hashable, Sendable, Identifiable {
    public let day: String
    public private(set) var blocked = 0
    public private(set) var allowed = 0
    public private(set) var failed = 0

    public init(day: String) {
        self.day = day
    }

    public var id: String { day }
    public var total: Int { blocked + allowed + failed }

    public mutating func count(_ outcome: QueryOutcome) {
        switch outcome {
        case .blocked: blocked += 1
        case .allowed: allowed += 1
        case .failed: failed += 1
        }
    }
}
