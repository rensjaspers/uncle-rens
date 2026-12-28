struct DatabaseEntry {
    let pattern: UnsafeRawBufferPointer
    let listIndex: Int
    let flags: RuleFlags
}

struct BestCandidate {
    let preference: MatchPreference
    private(set) var candidate: DatabaseEntry?

    init(preference: MatchPreference) {
        self.preference = preference
    }

    mutating func consider(_ entry: DatabaseEntry) {
        guard let candidate else {
            self.candidate = entry
            return
        }
        if isPreferred(entry, over: candidate) { self.candidate = entry }
    }

    private func isPreferred(_ entry: DatabaseEntry, over other: DatabaseEntry) -> Bool {
        let rankOrder = (entry.flags.rank, entry.pattern.count)
        let otherRankOrder = (other.flags.rank, other.pattern.count)
        switch preference {
        case .highestRank: return rankOrder > otherRankOrder
        case .mostSpecific: return (rankOrder.1, rankOrder.0) > (otherRankOrder.1, otherRankOrder.0)
        }
    }
}
