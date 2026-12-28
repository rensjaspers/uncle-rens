import Foundation

public struct FileWriter: Sendable {
    public enum Protection: Sendable {
        case availableAfterBoot
        case afterFirstUnlock
    }

    public init() {}

    public func write(_ data: Data, to url: URL, protection: Protection) throws {
        try data.write(to: url, options: makeOptions(for: protection))
    }

    private func makeOptions(for protection: Protection) -> Data.WritingOptions {
        #if canImport(Darwin)
            switch protection {
            case .availableAfterBoot: return [.atomic, .noFileProtection]
            case .afterFirstUnlock: return [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            }
        #else
            return .atomic
        #endif
    }
}
