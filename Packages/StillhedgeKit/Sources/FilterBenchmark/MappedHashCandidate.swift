import FilteringCore
import Foundation

struct MappedHashCandidate: SuffixMatching {
    private let engine: FilterEngine

    init(contentsOf url: URL) throws {
        let database = try FilterDatabase(contentsOf: url)
        engine = FilterEngine(userRules: nil, essentialRules: nil, listRules: database)
    }

    func containsSuffix(of name: String) -> Bool {
        engine.evaluate(name).isBlocked
    }
}
