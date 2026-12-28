import Foundation

public struct ActivityEvent: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let date: Date
    public let hostname: String
    public let outcome: QueryOutcome
    public let rule: String?
    public let listID: String?
    public let canonicalName: String?

    public init(
        id: UUID = UUID(), date: Date, hostname: String, outcome: QueryOutcome,
        match: RuleMatch? = nil, canonicalName: String? = nil
    ) {
        self.id = id
        self.date = date
        self.hostname = hostname
        self.outcome = outcome
        rule = match?.rule.text
        listID = match?.listID
        self.canonicalName = canonicalName
    }
}
