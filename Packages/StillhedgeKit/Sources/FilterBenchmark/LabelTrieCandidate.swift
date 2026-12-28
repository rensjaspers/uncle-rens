struct LabelTrieCandidate: SuffixMatching {
    private struct Node {
        var children: [Substring: Int32] = [:]
        var isTerminal = false
    }

    private var nodes = [Node()]

    init(domains: [String]) {
        for domain in domains { insert(domain) }
    }

    func containsSuffix(of name: String) -> Bool {
        var index = 0
        for label in name.split(separator: ".").reversed() {
            guard let next = nodes[index].children[label] else { return false }
            index = Int(next)
            if nodes[index].isTerminal { return true }
        }
        return false
    }

    private mutating func insert(_ domain: String) {
        var index = 0
        for label in domain.split(separator: ".").reversed() {
            index = findOrCreateChild(label, of: index)
        }
        nodes[index].isTerminal = true
    }

    private mutating func findOrCreateChild(_ label: Substring, of index: Int) -> Int {
        if let next = nodes[index].children[label] { return Int(next) }
        nodes.append(Node())
        nodes[index].children[label] = Int32(nodes.count - 1)
        return nodes.count - 1
    }
}
