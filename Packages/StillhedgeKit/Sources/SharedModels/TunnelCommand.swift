public enum TunnelCommand: Codable, Hashable, Sendable {
    case reloadConfiguration
    case reloadFilters
    case flushActivity
    case clearActivity
    case confirmBlockingProbe(hostname: String)
}
