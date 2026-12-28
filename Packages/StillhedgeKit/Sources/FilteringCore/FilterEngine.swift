import SharedModels

public struct FilterEngine: Sendable {
    private let userRules: FilterDatabase?
    private let essentialRules: FilterDatabase?
    private let listRules: FilterDatabase?

    public init(userRules: FilterDatabase?, essentialRules: FilterDatabase?, listRules: FilterDatabase?) {
        self.userRules = userRules
        self.essentialRules = essentialRules
        self.listRules = listRules
    }

    public var ruleCount: Int { (userRules?.ruleCount ?? 0) + (listRules?.ruleCount ?? 0) }

    public func evaluate(_ hostname: String) -> FilterDecision {
        var hostname = hostname
        return hostname.withUTF8 { evaluate(name: UnsafeRawBufferPointer($0)) }
    }

    public func evaluate(name: UnsafeRawBufferPointer) -> FilterDecision {
        if let match = userRules?.findMatch(forName: name, preferring: .mostSpecific) {
            return makeDecision(from: match)
        }
        if let match = essentialRules?.findMatch(forName: name, preferring: .highestRank) {
            return makeDecision(from: match)
        }
        guard let match = listRules?.findMatch(forName: name, preferring: .highestRank) else { return .unmatched }
        return makeDecision(from: match)
    }

    private func makeDecision(from match: RuleMatch) -> FilterDecision {
        switch match.rule.action {
        case .allow: .allowed(match)
        case .block: .blocked(match)
        }
    }
}
