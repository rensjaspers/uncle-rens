import Foundation

public struct FilterListState: Codable, Hashable, Sendable {
    public var entityTag: String?
    public var lastModified: String?
    public var sourceURL: URL?
    public var lastCheckedAt: Date?
    public var lastUpdatedAt: Date?
    public var byteCount = 0
    public var report: ParseReport?
    public var lastFailure: FilterListFailure?

    public init() {}

    public mutating func forgetContents() {
        report = nil
        entityTag = nil
        lastModified = nil
    }

    public var ruleCount: Int { report?.acceptedRuleCount ?? 0 }
}
