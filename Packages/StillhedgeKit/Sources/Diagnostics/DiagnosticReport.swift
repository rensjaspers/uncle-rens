import Foundation
import SharedModels

public struct DiagnosticReport: Sendable {
    private let configuration: AppConfiguration
    private let status: TunnelStatus?
    private let listStates: [String: FilterListState]
    private let statistics: DailyStatistics
    private let environment: [(name: String, value: String)]

    public init(
        configuration: AppConfiguration, status: TunnelStatus?, listStates: [String: FilterListState],
        statistics: DailyStatistics, environment: [(name: String, value: String)]
    ) {
        self.configuration = configuration
        self.status = status
        self.listStates = listStates
        self.statistics = statistics
        self.environment = environment
    }

    public func makeText() -> String {
        let sections = [environment, describeProtection(), describeResolvers(), describeLists(), describeStatistics()]
        return sections.map(format).joined(separator: "\n\n")
    }

    private func format(_ section: [(name: String, value: String)]) -> String {
        section.map { "\($0.name): \($0.value)" }.joined(separator: "\n")
    }

    private func describeProtection() -> [(name: String, value: String)] {
        [
            ("Tunnel", status?.condition.rawValue ?? "unknown"),
            ("Active rules", String(status?.ruleCount ?? 0)),
            ("Custom rules", String(configuration.userRules.count))
        ]
    }

    private func describeResolvers() -> [(name: String, value: String)] {
        [
            ("Upstream", describe(configuration.upstream)),
            ("Falls back to network resolver", String(configuration.fallsBackToNetworkResolver)),
            ("Network resolvers found", String(status?.networkResolverCount ?? 0))
        ]
    }

    private func describe(_ upstream: UpstreamSettings) -> String {
        switch upstream {
        case .system: "system"
        case .plain: "custom, plain"
        case .https: "custom, HTTPS"
        case .tls: "custom, TLS"
        case .quic: "custom, QUIC"
        }
    }

    private func describeLists() -> [(name: String, value: String)] {
        configuration.enabledListIDs.sorted().map { id in
            let state = listStates[id]
            let updated = state?.lastUpdatedAt?.ISO8601Format() ?? "never"
            let failure = state?.lastFailure?.rawValue ?? "none"
            return (describeListID(id), "\(state?.ruleCount ?? 0) rules, updated \(updated), failure \(failure)")
        }
    }

    private func describeListID(_ id: String) -> String {
        if configuration.customLists.contains(where: { $0.id == id }) { return "Custom list" }
        return "List \(id)"
    }

    private func describeStatistics() -> [(name: String, value: String)] {
        [
            ("Blocked today", String(statistics.blocked)), ("Allowed today", String(statistics.allowed)),
            ("Failed today", String(statistics.failed))
        ]
    }
}
