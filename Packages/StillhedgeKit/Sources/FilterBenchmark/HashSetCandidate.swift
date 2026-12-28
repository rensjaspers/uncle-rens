struct HashSetCandidate: SuffixMatching {
    private let domains: Set<String>

    init(domains: [String]) {
        self.domains = Set(domains)
    }

    func containsSuffix(of name: String) -> Bool {
        var suffix = name[...]
        while true {
            if domains.contains(String(suffix)) { return true }
            guard let dot = suffix.firstIndex(of: ".") else { return false }
            suffix = suffix[suffix.index(after: dot)...]
        }
    }
}
