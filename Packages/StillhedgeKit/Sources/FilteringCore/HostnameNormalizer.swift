import Foundation

public struct HostnameNormalizer: Sendable {
    private static let maximumHostnameLength = 253
    private static let maximumLabelLength = 63
    private static let asciiCompatiblePrefix = "xn--"
    private static let ideographicFullStops = CharacterSet(charactersIn: "\u{3002}\u{FF0E}\u{FF61}")

    private let punycode = PunycodeCodec()

    public init() {}

    public func normalize(_ hostname: String) -> String? {
        if isNormalized(hostname) { return hostname }
        let trimmed = hostname.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let ascii = convertToASCII(trimmed) else { return nil }
        let withoutRoot = removeTrailingDot(from: ascii.lowercased())
        guard isNormalized(withoutRoot) else { return nil }
        return withoutRoot
    }

    public func normalizePattern(_ pattern: String) -> String? {
        let lowercased = pattern.lowercased()
        guard !lowercased.isEmpty, lowercased.utf8.count <= Self.maximumHostnameLength else { return nil }
        guard lowercased.utf8.allSatisfy({ isPatternByte($0) }) else { return nil }
        return lowercased
    }

    public func makeDisplayName(for hostname: String) -> String {
        guard hostname.contains(Self.asciiCompatiblePrefix) else { return hostname }
        let labels = hostname.split(separator: ".", omittingEmptySubsequences: false)
        return labels.map { decodeLabel(String($0)) }.joined(separator: ".")
    }

    private func isNormalized(_ hostname: String) -> Bool {
        var labelLength = 0
        var previous = UInt8(ascii: ".")
        for byte in hostname.utf8 {
            guard isValidTransition(from: previous, to: byte) else { return false }
            labelLength += 1
            if byte == UInt8(ascii: ".") { labelLength = 0 }
            guard labelLength <= Self.maximumLabelLength else { return false }
            previous = byte
        }
        return isValidEnd(previous) && hostname.utf8.count <= Self.maximumHostnameLength
    }

    private func isValidTransition(from previous: UInt8, to byte: UInt8) -> Bool {
        if byte == UInt8(ascii: ".") { return isValidEnd(previous) }
        if byte == UInt8(ascii: "-") { return previous != UInt8(ascii: ".") }
        return isHostnameByte(byte)
    }

    private func isValidEnd(_ byte: UInt8) -> Bool {
        byte != UInt8(ascii: ".") && byte != UInt8(ascii: "-")
    }

    private func isHostnameByte(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "_"): true
        default: false
        }
    }

    private func isPatternByte(_ byte: UInt8) -> Bool {
        switch byte {
        case UInt8(ascii: "*"), UInt8(ascii: "."), UInt8(ascii: "-"): true
        default: isHostnameByte(byte)
        }
    }

    private func convertToASCII(_ hostname: String) -> String? {
        if hostname.utf8.allSatisfy({ $0 < 0x80 }) { return hostname }
        let mapped = hostname.lowercased().precomposedStringWithCompatibilityMapping.lowercased()
        let labels = mapped.components(separatedBy: Self.ideographicFullStops).joined(separator: ".")
            .split(separator: ".", omittingEmptySubsequences: false)
        let encoded = labels.compactMap { encodeLabel(String($0)) }
        guard encoded.count == labels.count else { return nil }
        return encoded.joined(separator: ".")
    }

    private func encodeLabel(_ label: String) -> String? {
        if label.utf8.allSatisfy({ $0 < 0x80 }) { return label }
        guard label.unicodeScalars.allSatisfy({ isAllowedInLabel($0) }) else { return nil }
        return punycode.encode(label).map { Self.asciiCompatiblePrefix + $0 }
    }

    private func isAllowedInLabel(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == "-" { return true }
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .nonspacingMark, .spacingMark, .enclosingMark, .decimalNumber, .letterNumber, .otherNumber,
             .otherSymbol, .modifierSymbol:
            return true
        default:
            return false
        }
    }

    private func decodeLabel(_ label: String) -> String {
        guard label.hasPrefix(Self.asciiCompatiblePrefix) else { return label }
        let encoded = String(label.dropFirst(Self.asciiCompatiblePrefix.count))
        guard let decoded = punycode.decode(encoded), encodeLabel(decoded) == label else { return label }
        return decoded
    }

    private func removeTrailingDot(from hostname: String) -> String {
        guard hostname.hasSuffix(".") else { return hostname }
        return String(hostname.dropLast())
    }
}
