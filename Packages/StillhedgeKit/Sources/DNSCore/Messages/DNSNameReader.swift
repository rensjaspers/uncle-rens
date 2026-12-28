struct DNSNameReader {
    struct Name: Equatable {
        let text: String
        let end: Int
    }

    private static let maximumJumps = 32
    private static let maximumLength = 254

    func readName(from message: [UInt8], at offset: Int) -> Name? {
        var cursor = Cursor(position: offset)
        while cursor.jumps <= Self.maximumJumps, cursor.length <= Self.maximumLength {
            guard cursor.position < message.count else { return nil }
            let length = Int(message[cursor.position])
            if length == 0 { return cursor.makeName() }
            guard cursor.advance(length: length, message: message) else { return nil }
        }
        return nil
    }

    private struct Cursor {
        private static let dot = UInt8(ascii: ".")
        private static let escape = UInt8(ascii: "\\")
        private static let firstCodeLetter = UInt8(ascii: "A")
        private static let visibleCharacters = UInt8(ascii: "!")...UInt8(ascii: "~")

        var position: Int
        var text: [UInt8] = []
        var length = 0
        var jumps = 0
        var end: Int?

        func makeName() -> Name {
            Name(text: String(decoding: text, as: UTF8.self), end: end ?? position + 1)
        }

        mutating func advance(length: Int, message: [UInt8]) -> Bool {
            switch length & 0xC0 {
            case 0x00: appendLabel(length: length, message: message)
            case 0xC0: followPointer(length: length, message: message)
            default: false
            }
        }

        private mutating func appendLabel(length: Int, message: [UInt8]) -> Bool {
            let start = position + 1
            guard start + length <= message.count else { return false }
            if !text.isEmpty { text.append(Self.dot) }
            for byte in message[start..<start + length] { appendCharacter(lowercase(byte)) }
            position = start + length
            self.length += length + 1
            return true
        }

        private mutating func appendCharacter(_ byte: UInt8) {
            if Self.visibleCharacters.contains(byte) && byte != Self.dot && byte != Self.escape {
                return text.append(byte)
            }
            text += [Self.escape, Self.firstCodeLetter + byte / 16, Self.firstCodeLetter + byte % 16]
        }

        private mutating func followPointer(length: Int, message: [UInt8]) -> Bool {
            guard position + 1 < message.count else { return false }
            if end == nil { end = position + 2 }
            jumps += 1
            position = (length & 0x3F) << 8 | Int(message[position + 1])
            return true
        }

        private func lowercase(_ byte: UInt8) -> UInt8 {
            if (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte) { return byte | 0x20 }
            return byte
        }
    }
}
