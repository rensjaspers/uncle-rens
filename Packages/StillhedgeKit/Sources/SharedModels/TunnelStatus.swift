import Foundation

public struct TunnelStatus: Codable, Hashable, Sendable {
    public enum Condition: String, Codable, Sendable {
        case stopped
        case connecting
        case filtering
        case waitingForNetwork
        case missingFilters
        case bypassing
        case resolverUnreachable
    }

    public var condition: Condition
    public var updatedAt: Date
    public var ruleCount: Int
    public var networkResolverCount: Int
    public var generationID: String?

    public init(
        condition: Condition, updatedAt: Date, ruleCount: Int = 0, networkResolverCount: Int = 0,
        generationID: String? = nil
    ) {
        self.condition = condition
        self.updatedAt = updatedAt
        self.ruleCount = ruleCount
        self.networkResolverCount = networkResolverCount
        self.generationID = generationID
    }
}
