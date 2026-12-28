import SharedModels
import Testing

@testable import FilteringCore

struct FilterListParserTests {
    private let parser = FilterListParser()

    @Test(arguments: [
        ("example.com##.ad", UnsupportedRuleReason.cosmetic),
        ("||example.com/ads/*", .urlPath),
        ("/ads[0-9]+/", .regularExpression),
        ("||example.com^$third-party", .contextModifier),
        ("||example.com^$dnsrewrite=1.2.3.4", .redirect),
        ("||example.com^$sparkle", .unknownModifier),
        ("||com^", .tooBroad),
        ("||*^", .tooBroad),
        ("-ad-banner.", .ambiguousPattern),
        ("||1.2.3.4^", .ipAddress),
        ("||exa mple.com^", .ambiguousPattern)
    ])
    func reportsUnsupportedAdblockSyntax(line: String, reason: UnsupportedRuleReason) {
        #expect(parser.parseLine(line[...], format: .adblock) == .unsupported(reason))
    }

    @Test func parsesHostsLines() {
        let rules = ["a.example.com", "b.example.com"].map { FilterRule(pattern: $0, scope: .exact, action: .block) }
        #expect(parser.parseLine("0.0.0.0 A.example.com b.example.com # note", format: .hosts) == .rules(rules))
        #expect(parser.parseLine("127.0.0.1 localhost", format: .hosts) == .ignored)
        #expect(parser.parseLine("192.0.2.1 example.com", format: .hosts) == .unsupported(.redirect))
    }

    @Test func keepsPlainDomainsExact() {
        let rule = FilterRule(pattern: "example.com", scope: .exact, action: .block)
        #expect(parser.parseLine("example.com", format: .domains) == .rules([rule]))
        #expect(parser.parseLine("com", format: .domains) == .unsupported(.tooBroad))
        #expect(parser.parseLine("<html>", format: .domains) == .unsupported(.invalidHostname))
    }

    @Test func detectsFormats() {
        #expect(parser.detectFormat(of: "! Title\n||a.com^") == .adblock)
        #expect(parser.detectFormat(of: "# hosts\n0.0.0.0 a.com\n0.0.0.0 b.com") == .hosts)
        #expect(parser.detectFormat(of: "# domains\na.com\nb.com") == .domains)
    }

    @Test func countsAcceptedAndUnsupportedLines() {
        let report = parser.parse("! x\r\n||a.com^\r\n||b.com^$popup\r\n##.ad\r\n") { _ in }
        #expect(report.acceptedRuleCount == 1)
        #expect(report.unsupportedCounts == [.contextModifier: 1, .cosmetic: 1])
        #expect(report.samples.map(\.line) == [3, 4])
    }

    @Test func detectsHostsFormatAfterLongHeader() {
        let header = (0..<300).map { "# comment \($0)" }.joined(separator: "\n")
        #expect(FilterListParser().detectFormat(of: header + "\n0.0.0.0 ads.com") == .hosts)
    }
}
