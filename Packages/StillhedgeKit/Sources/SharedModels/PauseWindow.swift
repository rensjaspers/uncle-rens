import Foundation

public struct PauseWindow: Codable, Hashable, Sendable {
    public let start: Date
    public let end: Date?

    public init(start: Date, end: Date?) {
        self.start = start
        self.end = end
    }

    public init(start: Date, duration: PauseDuration) {
        self.init(start: start, end: duration.minutes.map { start.addingTimeInterval(Double($0) * 60) })
    }

    public func isActive(at date: Date) -> Bool {
        guard let end else { return true }
        return date >= start && date < end
    }
}
