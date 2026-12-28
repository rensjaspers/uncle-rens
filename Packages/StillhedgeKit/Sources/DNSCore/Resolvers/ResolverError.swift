public enum ResolverError: Error, Equatable, Sendable {
    case noUpstream
    case serverFailure
    case timedOut
    case invalidResponse
    case connectionClosed
}
