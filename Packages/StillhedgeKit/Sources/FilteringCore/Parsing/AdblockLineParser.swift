import SharedModels

struct AdblockLineParser: Sendable {
    private static let exceptionPrefix = "@@"
    private static let cosmeticMarkers = ["##", "#@#", "#?#", "#$#", "#%#", "#@$#", "#@?#", "$$", "$@$"]

    private let hostsParser = HostsLineParser()
    private let patternParser = AdblockPatternParser()

    func parse(_ line: Substring) -> ParsedLine {
        if let rule = parsePlainDomainRule(line) { return .rules([rule]) }
        if line.first == "!" || line.first == "[" { return .ignored }
        if Self.cosmeticMarkers.contains(where: { line.contains($0) }) { return .unsupported(.cosmetic) }
        if line.first == "#" { return .ignored }
        if line.contains(where: { $0 == " " || $0 == "\t" }) { return hostsParser.parse(line) }
        return parseNetworkRule(line)
    }

    private func parsePlainDomainRule(_ line: Substring) -> FilterRule? {
        let bytes = line.utf8
        guard bytes.starts(with: "||".utf8), bytes.last == UInt8(ascii: "^") else { return nil }
        guard let hostname = String(bytes.dropFirst(2).dropLast()) else { return nil }
        guard let pattern = patternParser.parsePlainHostname(hostname) else { return nil }
        return FilterRule(pattern: pattern, scope: .subtree, action: .block)
    }

    private func parseNetworkRule(_ line: Substring) -> ParsedLine {
        let isException = line.hasPrefix(Self.exceptionPrefix)
        var body = line
        if isException { body = line.dropFirst(Self.exceptionPrefix.count) }
        do {
            return try makeRule(from: body, action: selectAction(isException: isException))
        } catch {
            return .unsupported(error)
        }
    }

    private func makeRule(from body: Substring, action: RuleAction) throws(UnsupportedRuleReason) -> ParsedLine {
        if body.first == "/", isRegularExpression(body) { throw .regularExpression }
        let parts = splitModifiers(from: body)
        let pattern = try patternParser.parse(parts.pattern)
        let modifiers = try RuleModifiers(parsing: parts.modifiers)
        let rule = FilterRule(
            pattern: pattern.text, scope: pattern.scope, action: action, isImportant: modifiers.isImportant)
        if modifiers.isExclusion { return .exclusion(rule) }
        return .rules([rule])
    }

    private func isRegularExpression(_ body: Substring) -> Bool {
        body.dropFirst().contains("/") && (body.last == "/" || body.contains("/$"))
    }

    private func splitModifiers(from body: Substring) -> (pattern: Substring, modifiers: Substring?) {
        guard let separator = body.firstIndex(of: "$") else { return (body, nil) }
        return (body[..<separator], body[body.index(after: separator)...])
    }

    private func selectAction(isException: Bool) -> RuleAction {
        if isException { return .allow }
        return .block
    }
}
