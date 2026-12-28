import Foundation

public struct FetchRequest: Sendable, Equatable {
    public let url: URL
    public let entityTag: String?
    public let lastModified: String?
    public let maximumByteCount: Int
}

public enum FetchResult: Sendable, Equatable {
    case notModified
    case downloaded(data: Data, entityTag: String?, lastModified: String?)
}

public protocol ListFetching: Sendable {
    func fetch(_ request: FetchRequest) async throws -> FetchResult
}
