import Foundation
import SharedModels
import Testing

@testable import FilteringCore

func makeDatabase(_ lines: [String], lists: [String] = ["list"]) throws -> FilterDatabase {
    var builder = FilterDatabaseBuilder()
    let index = builder.addList(id: lists[0])
    let parser = FilterListParser()
    for line in lines { append(parser.parseLine(line[...], format: .adblock), to: &builder, listIndex: index) }
    return try open(builder.build())
}

func append(_ line: ParsedLine, to builder: inout FilterDatabaseBuilder, listIndex: UInt16) {
    switch line {
    case .rules(let rules): rules.forEach { builder.append($0, listIndex: listIndex) }
    case .exclusion(let rule): builder.exclude(rule, listIndex: listIndex)
    case .ignored, .unsupported: Issue.record("unexpected line \(line)")
    }
}

func open(_ data: Data) throws -> FilterDatabase {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).swdb")
    try data.write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    return try FilterDatabase(contentsOf: url)
}

struct FilterDatabaseTests {
    @Test(arguments: [
        ("||ads.example.com^", "ads.example.com", true),
        ("||ads.example.com^", "x.ads.example.com", true),
        ("||ads.example.com^", "example.com", false),
        ("||ads.example.com^", "badads.example.com", false),
        ("|ads.example.com^", "x.ads.example.com", false),
        ("|ads.example.com^", "ads.example.com", true),
        ("*.example.com^", "example.com", false),
        ("*.example.com^", "a.example.com", true),
        ("||ads*.example.com^", "ads12.example.com", true),
        ("||ads*.example.com^", "x.ads12.example.com", true),
        ("||ads*.example.com^", "xads12.example.com", false),
        ("-ulog.*.kwaipros.com^", "a-ulog.eu.kwaipros.com", true),
        ("-ulog.*.kwaipros.com^", "ulog.eu.kwaipros.com", false),
        (".doublepimp.com^", "cdn.doublepimp.com", true),
        (".doublepimp.com^", "doublepimp.com", false),
        ("||adserver.*^", "adserver.example.org", true)
    ])
    func matchesScopes(rule: String, hostname: String, isBlocked: Bool) throws {
        let match = try makeDatabase([rule]).findMatch(for: hostname, preferring: .highestRank)
        #expect((match != nil) == isBlocked)
    }

    @Test func prefersExceptionsAndImportance() throws {
        let allowed = try makeDatabase(["||example.com^", "@@||ok.example.com^"])
        #expect(allowed.findMatch(for: "ok.example.com", preferring: .highestRank)?.rule.action == .allow)
        #expect(allowed.findMatch(for: "no.example.com", preferring: .highestRank)?.rule.action == .block)
        let important = try makeDatabase(["||example.com^$important", "@@||ok.example.com^"])
        #expect(important.findMatch(for: "ok.example.com", preferring: .highestRank)?.rule.action == .block)
    }

    @Test func prefersMostSpecificUserRule() throws {
        let database = try makeDatabase(["@@||example.com^", "||ads.example.com^"])
        #expect(database.findMatch(for: "ads.example.com", preferring: .mostSpecific)?.rule.action == .block)
        #expect(database.findMatch(for: "www.example.com", preferring: .mostSpecific)?.rule.action == .allow)
    }

    @Test func removesDuplicatesAndExcludedRules() throws {
        let database = try makeDatabase(["||a.com^", "||a.com^", "||b.com^", "||b.com^$badfilter"])
        #expect(database.ruleCount == 1)
        #expect(database.findMatch(for: "b.com", preferring: .highestRank) == nil)
    }

    @Test func reportsMatchingRuleAndList() throws {
        let match = try makeDatabase(["||ads.example.com^"], lists: ["hagezi"])
            .findMatch(for: "x.ads.example.com", preferring: .highestRank)
        #expect(match?.listID == "hagezi")
        #expect(match?.rule.text == "||ads.example.com^")
    }

    @Test func acceptsEmptyDatabase() throws {
        #expect(try makeDatabase([]).findMatch(for: "example.com", preferring: .highestRank) == nil)
    }

    private func makeSingleRuleData() throws -> Data {
        var builder = FilterDatabaseBuilder()
        let index = builder.addList(id: "list")
        builder.append(FilterRule(pattern: "ads.example.com", scope: .subtree, action: .block), listIndex: index)
        return try builder.build()
    }

    @Test func rejectsEveryCorruptedByteAndTruncation() throws {
        let data = try makeSingleRuleData()
        for offset in data.indices where !(40..<64).contains(offset) {
            var corrupted = data
            corrupted[offset] ^= 0x40
            #expect(throws: FilterDatabaseError.self) { _ = try open(corrupted) }
        }
        for length in [0, 10, 63, data.count - 1] {
            #expect(throws: FilterDatabaseError.self) { _ = try open(data.prefix(length)) }
        }
    }

    private func makeRandomName() -> String {
        (0..<Int.random(in: 2...5)).compactMap { _ in ["a", "b", "ads", "cdn", "com", "net"].randomElement() }
            .joined(separator: ".")
    }

    @Test func agreesWithReferenceModel() throws {
        let blocked = Set((0..<200).map { _ in makeRandomName() })
        let database = try makeDatabase(blocked.map { "||\($0)^" })
        for _ in 0..<2000 {
            let name = makeRandomName()
            let parts = name.split(separator: ".")
            let expected = parts.indices.contains { blocked.contains(parts[$0...].joined(separator: ".")) }
            #expect((database.findMatch(for: name, preferring: .highestRank) != nil) == expected)
        }
    }

    private func findsAllHosts(in database: FilterDatabase, prefix: String) -> Bool {
        (0..<1000).allSatisfy {
            database.findMatch(for: "\(prefix).host\($0).example.com", preferring: .highestRank) != nil
        }
    }

    @Test func supportsConcurrentReaders() async throws {
        let database = try makeDatabase((0..<1000).map { "||host\($0).example.com^" })
        await withTaskGroup(of: Bool.self) { group in
            for task in 0..<16 {
                group.addTask { findsAllHosts(in: database, prefix: "t\(task)") }
            }
            for await succeeded in group { #expect(succeeded) }
        }
    }

    @Test(.timeLimit(.minutes(1))) func compilesCrowdedBucketQuickly() throws {
        var builder = FilterDatabaseBuilder()
        let index = builder.addList(id: "list")
        for number in 0..<100_000 {
            builder.append(
                FilterRule(pattern: "a\(number % 50_000)*.com", scope: .anchoredWildcard, action: .block), listIndex: index)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).swdb")
        try builder.build().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try FilterDatabase(contentsOf: url).ruleCount == 50_000)
    }
}
