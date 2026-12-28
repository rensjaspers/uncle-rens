import FilteringCore
import Foundation
import SharedModels

struct BenchmarkRunner {
    private static let queryCount = 200_000
    private static let databaseURL = FileManager.default.temporaryDirectory.appendingPathComponent("bench.swdb")

    private let files: [URL]
    private let parser = FilterListParser()
    private let memory = MemoryProbe()
    private let clock = ContinuousClock()

    init(files: [URL]) {
        self.files = files
    }

    func run(candidate name: String) throws {
        if name == "compile" { return try measureCompilation() }
        if name == "mapped-hash" { return try measureMappedDatabase() }
        let domains = try readDomains()
        let before = memory.readFootprint().privateMegabytes
        guard let candidate = makeCandidate(name, domains: domains) else { return print("unknown candidate \(name)") }
        let growth = memory.readFootprint().privateMegabytes - before
        report(name, memory: growth, candidate: candidate, queries: makeQueries(from: domains))
    }

    private func makeCandidate(_ name: String, domains: [String]) -> (any SuffixMatching)? {
        switch name {
        case "hash-set": HashSetCandidate(domains: domains)
        case "label-trie": LabelTrieCandidate(domains: domains)
        case "radix-tree": RadixTreeCandidate(domains: domains)
        case "sorted-blob": SortedBlobCandidate(domains: domains)
        default: nil
        }
    }

    private func readDomains() throws -> [String] {
        var domains: Set<String> = []
        for file in files {
            _ = parser.parse(try String(contentsOf: file, encoding: .utf8)) { line in
                guard case .rules(let rules) = line else { return }
                for rule in rules where rule.scope == .subtree { domains.insert(rule.pattern) }
            }
        }
        return domains.sorted()
    }

    private func makeQueries(from domains: [String]) -> [String] {
        let step = max(1, domains.count / (Self.queryCount / 2))
        let hits = stride(from: 0, to: domains.count, by: step).map { "cdn." + domains[$0] }
        let misses = hits.indices.map { "www.site\($0).example.org" }
        return zip(hits, misses).flatMap { [$0, $1] }
    }

    private func measureCompilation() throws {
        var builder = FilterDatabaseBuilder()
        let start = clock.now
        for file in files { try addList(file, to: &builder) }
        let data = try builder.build()
        try data.write(to: Self.databaseURL, options: .atomic)
        print("compile: \(clock.now - start), records \(builder.recordCount), file \(data.count) bytes")
        printPeakMemory()
    }

    private func addList(_ file: URL, to builder: inout FilterDatabaseBuilder) throws {
        let index = builder.addList(id: file.lastPathComponent)
        let text = try String(contentsOf: file, encoding: .utf8)
        let report = parser.parse(text) { append($0, to: &builder, listIndex: index) }
        print(file.lastPathComponent, report.format, report.acceptedRuleCount, report.unsupportedCounts)
    }

    private func printPeakMemory() {
        #if os(Linux)
        print("peak resident memory: \(memory.readPeakMegabytes()) MB")
        #endif
    }

    private func append(_ line: ParsedLine, to builder: inout FilterDatabaseBuilder, listIndex: UInt16) {
        switch line {
        case .rules(let rules): for rule in rules { builder.append(rule, listIndex: listIndex) }
        case .exclusion(let rule): builder.exclude(rule, listIndex: listIndex)
        default: break
        }
    }

    private func measureMappedDatabase() throws {
        let before = memory.readFootprint()
        let start = clock.now
        let database = try MappedHashCandidate(contentsOf: Self.databaseURL)
        print("open and verify: \(clock.now - start)")
        let after = memory.readFootprint()
        print("file-backed clean pages: \(after.fileBackedMegabytes - before.fileBackedMegabytes) MB")
        let queries = makeQueries(from: try readDomains())
        report("mapped-hash", memory: after.privateMegabytes - before.privateMegabytes,
               candidate: database, queries: queries)
    }

    private func report(_ name: String, memory: Double, candidate: any SuffixMatching, queries: [String]) {
        var hitCount = 0
        let start = clock.now
        for query in queries where candidate.containsSuffix(of: query) { hitCount += 1 }
        let elapsed = clock.now - start
        print("\(name): \(elapsed / queries.count) per lookup, \(hitCount)/\(queries.count) hits, \(memory) MB private")
    }
}
