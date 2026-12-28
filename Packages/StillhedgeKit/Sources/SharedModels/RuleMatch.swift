public struct RuleMatch: Hashable, Codable, Sendable {
    public let rule: FilterRule
    public let listID: String

    public init(rule: FilterRule, listID: String) {
        self.rule = rule
        self.listID = listID
    }
}
