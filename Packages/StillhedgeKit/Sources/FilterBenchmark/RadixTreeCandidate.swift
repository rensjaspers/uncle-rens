struct RadixTreeCandidate: SuffixMatching {
    private struct Node {
        var labelStart: Int32
        var labelLength: Int32
        var firstChild: Int32 = -1
        var nextSibling: Int32 = -1
        var isTerminal = false
    }

    private var nodes = [Node(labelStart: 0, labelLength: 0)]
    private var bytes: [UInt8] = []

    init(domains: [String]) {
        for domain in domains { insert(Array(domain.utf8.reversed())) }
    }

    func containsSuffix(of name: String) -> Bool {
        let key = Array(name.utf8.reversed())
        var (position, node) = (0, 0)
        while position < key.count {
            guard let child = findChild(of: node, startingWith: key[position]) else { return false }
            guard countCommonPrefix(child, key, position) == nodes[child].labelLength else { return false }
            position += Int(nodes[child].labelLength)
            node = child
            if isMatch(node, key, position) { return true }
        }
        return false
    }

    private mutating func insert(_ key: [UInt8]) {
        var (position, node) = (0, 0)
        while position < key.count {
            guard let child = findChild(of: node, startingWith: key[position]) else {
                return appendLeaf(to: node, key: key[position...])
            }
            position += matchOrSplit(child, key, position)
            node = child
        }
        nodes[node].isTerminal = true
    }

    private mutating func matchOrSplit(_ child: Int, _ key: [UInt8], _ position: Int) -> Int {
        let common = countCommonPrefix(child, key, position)
        if common < Int(nodes[child].labelLength) { splitNode(child, at: common) }
        return common
    }

    private func isMatch(_ node: Int, _ key: [UInt8], _ position: Int) -> Bool {
        nodes[node].isTerminal && (position == key.count || key[position] == UInt8(ascii: "."))
    }

    private func findChild(of node: Int, startingWith byte: UInt8) -> Int? {
        var child = nodes[node].firstChild
        while child >= 0 {
            if bytes[Int(nodes[Int(child)].labelStart)] == byte { return Int(child) }
            child = nodes[Int(child)].nextSibling
        }
        return nil
    }

    private func countCommonPrefix(_ node: Int, _ key: [UInt8], _ position: Int) -> Int {
        let start = Int(nodes[node].labelStart)
        let limit = min(Int(nodes[node].labelLength), key.count - position)
        var count = 0
        while count < limit, bytes[start + count] == key[position + count] { count += 1 }
        return count
    }

    private mutating func appendLeaf(to parent: Int, key: ArraySlice<UInt8>) {
        var leaf = Node(labelStart: Int32(bytes.count), labelLength: Int32(key.count))
        bytes.append(contentsOf: key)
        leaf.isTerminal = true
        leaf.nextSibling = nodes[parent].firstChild
        nodes.append(leaf)
        nodes[parent].firstChild = Int32(nodes.count - 1)
    }

    private mutating func splitNode(_ node: Int, at length: Int) {
        var tail = nodes[node]
        tail.labelStart += Int32(length)
        tail.labelLength -= Int32(length)
        tail.nextSibling = -1
        nodes.append(tail)
        nodes[node].labelLength = Int32(length)
        nodes[node].firstChild = Int32(nodes.count - 1)
        nodes[node].isTerminal = false
    }
}
