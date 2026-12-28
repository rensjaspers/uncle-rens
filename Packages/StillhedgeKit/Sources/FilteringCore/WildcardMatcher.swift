struct WildcardMatcher {
    private static let star = UInt8(ascii: "*")
    private static let dot = UInt8(ascii: ".")

    func matches(pattern: UnsafeRawBufferPointer, name: UnsafeRawBufferPointer) -> Bool {
        var cursor = Cursor()
        while cursor.name < name.count {
            guard advance(&cursor, pattern: pattern, name: name) else { return false }
        }
        while cursor.pattern < pattern.count, pattern[cursor.pattern] == Self.star { cursor.pattern += 1 }
        return cursor.pattern == pattern.count
    }

    func matchesAtLabelBoundary(pattern: UnsafeRawBufferPointer, name: UnsafeRawBufferPointer) -> Bool {
        if matches(pattern: pattern, name: name) { return true }
        for index in name.indices where name[index] == Self.dot {
            let remainder = UnsafeRawBufferPointer(rebasing: name[(index + 1)...])
            if matches(pattern: pattern, name: remainder) { return true }
        }
        return false
    }

    private func advance(
        _ cursor: inout Cursor, pattern: UnsafeRawBufferPointer, name: UnsafeRawBufferPointer
    ) -> Bool {
        if cursor.pattern < pattern.count, pattern[cursor.pattern] == Self.star {
            cursor.rememberStar()
            return true
        }
        if cursor.pattern < pattern.count, pattern[cursor.pattern] == name[cursor.name] {
            cursor.advanceBoth()
            return true
        }
        return cursor.backtrack()
    }

    private struct Cursor {
        var pattern = 0
        var name = 0
        var starPattern: Int?
        var starName = 0

        mutating func rememberStar() {
            starPattern = pattern
            starName = name
            pattern += 1
        }

        mutating func advanceBoth() {
            pattern += 1
            name += 1
        }

        mutating func backtrack() -> Bool {
            guard let starPattern else { return false }
            starName += 1
            name = starName
            pattern = starPattern + 1
            return true
        }
    }
}
