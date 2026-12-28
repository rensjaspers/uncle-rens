struct IPAddressDetector: Sendable {
    func isIPAddress(_ text: some StringProtocol) -> Bool {
        if text.utf8.contains(UInt8(ascii: ":")) { return true }
        guard let last = text.unicodeScalars.last, ("0"..."9").contains(last) else { return false }
        return isIPv4Address(text)
    }

    func isBlockingAddress(_ text: some StringProtocol) -> Bool {
        text == "0.0.0.0" || text == "127.0.0.1" || text == "::" || text == "::1"
    }

    private func isIPv4Address(_ text: some StringProtocol) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 4 && parts.allSatisfy { UInt8($0) != nil }
    }
}
