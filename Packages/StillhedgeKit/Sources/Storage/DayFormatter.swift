import Foundation

public struct DayFormatter: Sendable {
    private let calendar: Calendar

    public init(calendar: Calendar = .autoupdatingCurrent) {
        self.calendar = calendar
    }

    public func format(_ date: Date, daysEarlier: Int = 0) -> String {
        let gregorian = makeGregorianCalendar()
        let date = gregorian.date(byAdding: .day, value: -daysEarlier, to: date) ?? date
        let parts = gregorian.dateComponents([.year, .month, .day], from: date)
        return [pad(parts.year, 4), pad(parts.month, 2), pad(parts.day, 2)].joined(separator: "-")
    }

    private func makeGregorianCalendar() -> Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        return gregorian
    }

    private func pad(_ value: Int?, _ length: Int) -> String {
        let text = String(value ?? 0)
        return String(repeating: "0", count: max(0, length - text.count)) + text
    }
}
