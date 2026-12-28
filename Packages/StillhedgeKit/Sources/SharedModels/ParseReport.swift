public struct ParseReport: Codable, Hashable, Sendable {
    public struct Sample: Codable, Hashable, Sendable {
        public let line: Int
        public let text: String
        public let reason: UnsupportedRuleReason

        public init(line: Int, text: String, reason: UnsupportedRuleReason) {
            self.line = line
            self.text = text
            self.reason = reason
        }
    }

    private static let maximumSampleCount = 50
    private static let maximumSampleLength = 200

    public private(set) var format: FilterListFormat
    public private(set) var acceptedRuleCount = 0
    public private(set) var unsupportedCounts: [UnsupportedRuleReason: Int] = [:]
    public private(set) var samples: [Sample] = []

    public init(format: FilterListFormat) {
        self.format = format
    }

    public var unsupportedRuleCount: Int { unsupportedCounts.values.reduce(0, +) }

    public mutating func recordAccepted(_ count: Int) {
        acceptedRuleCount += count
    }

    public mutating func recordUnsupported(_ reason: UnsupportedRuleReason, line: Int, text: @autoclosure () -> String) {
        unsupportedCounts[reason, default: 0] += 1
        guard samples.count < Self.maximumSampleCount else { return }
        samples.append(Sample(line: line, text: String(text().prefix(Self.maximumSampleLength)), reason: reason))
    }
}
