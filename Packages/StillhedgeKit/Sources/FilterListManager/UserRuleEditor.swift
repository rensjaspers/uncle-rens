import FilteringCore
import SharedModels

public struct UserRuleEditor: Sendable {
    private let parser = FilterListParser()
    private let normalizer = HostnameNormalizer()

    public init() {}

    public func makeRule(for hostname: String, action: RuleAction) -> String? {
        guard let normalized = normalizer.normalize(hostname), normalized.contains(".") else { return nil }
        return FilterRule(pattern: normalized, scope: .subtree, action: action).text
    }

    public func normalizeInput(_ text: String) -> Result<String, UnsupportedRuleReason> {
        let trimmed = text.trimmingPrefix { $0.isWhitespace }
        if let rule = makeRule(for: String(trimmed), action: .block) { return .success(rule) }
        switch parser.parseLine(trimmed, format: .adblock) {
        case .rules(let rules) where rules.count == 1: return .success(rules[0].text)
        case .unsupported(let reason): return .failure(reason)
        default: return .failure(.ambiguousPattern)
        }
    }

    public func add(_ rule: String, to rules: [String]) -> [String] {
        let opposite = makeOpposite(of: rule)
        return rules.filter { $0 != rule && $0 != opposite } + [rule]
    }

    private func makeOpposite(of rule: String) -> String {
        if rule.hasPrefix("@@") { return String(rule.dropFirst(2)) }
        return "@@" + rule
    }
}
