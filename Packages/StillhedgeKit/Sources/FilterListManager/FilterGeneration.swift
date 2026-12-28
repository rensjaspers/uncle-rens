import Foundation

public struct FilterGeneration: Codable, Hashable, Sendable, Identifiable {
    public struct Content: Codable, Hashable, Sendable {
        public let listID: String
        public let updatedAt: Date?

        public init(listID: String, updatedAt: Date?) {
            self.listID = listID
            self.updatedAt = updatedAt
        }
    }

    public let id: String
    public let createdAt: Date
    public let ruleCount: Int
    public let contents: [Content]

    public init(id: String, createdAt: Date, ruleCount: Int, contents: [Content]) {
        self.id = id
        self.createdAt = createdAt
        self.ruleCount = ruleCount
        self.contents = contents
    }
}

public struct GenerationIndex: Codable, Hashable, Sendable {
    public var activeID: String?
    public var isPinned = false
    public var appliedListIDs: Set<String>?
    public var generations: [FilterGeneration] = []

    public init() {}

    public var active: FilterGeneration? { generations.first { $0.id == activeID } }
}
