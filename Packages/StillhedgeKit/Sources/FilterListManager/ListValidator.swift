import FilteringCore
import Foundation
import SharedModels

public struct ListValidator: Sendable {
    private static let minimumRetainedShare = 0.2
    private static let shrinkCheckThreshold = 1000
    private static let maximumWildcardCount = 20_000
    private static let maximumRuleCount = 1_000_000

    private let parser = FilterListParser()

    public init() {}

    public func validate(_ data: Data, previousRuleCount: Int) throws(FilterListFailure) -> ParseReport {
        var wildcardCount = 0
        let report = parser.parse(try decode(data)) { wildcardCount += countWildcards(in: $0) }
        guard wildcardCount <= Self.maximumWildcardCount, report.acceptedRuleCount <= Self.maximumRuleCount else {
            throw .tooLarge
        }
        guard report.acceptedRuleCount > 0 else { throw .noUsableRules }
        try requirePlausibleCount(report.acceptedRuleCount, previous: previousRuleCount)
        return report
    }

    func requirePlausibleCount(_ count: Int, previous: Int) throws(FilterListFailure) {
        if isSuspiciouslySmall(count, previous: previous) { throw .suspiciousShrink }
    }

    private func decode(_ data: Data) throws(FilterListFailure) -> String {
        guard let text = String(data: data, encoding: .utf8), !text.utf8.contains(0) else { throw .notText }
        guard !isMarkup(text) else { throw .notAFilterList }
        return text
    }

    private func isSuspiciouslySmall(_ count: Int, previous: Int) -> Bool {
        previous >= Self.shrinkCheckThreshold && count < Int(Double(previous) * Self.minimumRetainedShare)
    }

    private func countWildcards(in line: ParsedLine) -> Int {
        guard case .rules(let rules) = line else { return 0 }
        return rules.count { $0.scope == .wildcard || $0.scope == .anchoredWildcard }
    }

    private func isMarkup(_ text: String) -> Bool {
        let start = text.prefix(512).lowercased()
        return ["<!doctype", "<html", "<?xml"].contains { start.contains($0) }
    }
}
