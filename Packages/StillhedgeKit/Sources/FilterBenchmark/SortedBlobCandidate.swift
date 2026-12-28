struct SortedBlobCandidate: SuffixMatching {
    private var offsets: [UInt32] = [0]
    private var blob: [UInt8] = []

    init(domains: [String]) {
        let reversedDomains = Set(domains).map { Array($0.utf8.reversed()) }
        for key in reversedDomains.sorted(by: { $0.lexicographicallyPrecedes($1) }) {
            blob.append(contentsOf: key)
            offsets.append(UInt32(blob.count))
        }
    }

    func containsSuffix(of name: String) -> Bool {
        let key = Array(name.utf8.reversed())
        for end in key.indices where key[end] == UInt8(ascii: ".") {
            if containsKey(key[..<end]) { return true }
        }
        return containsKey(key[...])
    }

    private func containsKey(_ key: ArraySlice<UInt8>) -> Bool {
        var low = 0
        var high = offsets.count - 1
        while low < high {
            let middle = (low + high) / 2
            let candidate = blob[Int(offsets[middle])..<Int(offsets[middle + 1])]
            if candidate.elementsEqual(key) { return true }
            if candidate.lexicographicallyPrecedes(key) { low = middle + 1 } else { high = middle }
        }
        return false
    }
}
