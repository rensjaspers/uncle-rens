struct SignalingHostnames {
    enum Answer {
        case nameError
        case empty
    }

    private static let browserCanary = "use-application-dns.net"
    private static let designatedResolver = "_dns.resolver.arpa"
    private static let privateRelay: Set<String> = ["mask.icloud.com", "mask-h2.icloud.com"]

    func findAnswer(for hostname: String, policy: FilterPolicy, isPaused: Bool) -> Answer? {
        if hostname == Self.designatedResolver { return .empty }
        if !policy.allowsPrivateRelay, Self.privateRelay.contains(hostname) { return .nameError }
        if !isPaused, policy.signalsLocalFiltering, hostname == Self.browserCanary { return .nameError }
        return nil
    }
}
