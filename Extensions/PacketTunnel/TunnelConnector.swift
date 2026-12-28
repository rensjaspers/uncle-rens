import DNSCore
import Foundation
import SharedModels
import Storage

actor TunnelConnector {
    private static let resolverAttempts = 5
    private static let resolverRetryDelay = Duration.milliseconds(300)
    private static let networkSettleDelay = Duration.milliseconds(400)
    private static let recoveryDelays: [Duration] = [.seconds(10), .seconds(60), .seconds(300)]

    private let interface: TunnelInterface
    private let settings: SettingsStore
    private let resolverStore: ResolverStore
    private let reporter: TunnelStatusReporter
    private let resolverFactory = ResolverFactory()
    private let resolverReader = SystemResolverReader()
    private let settingsBuilder = TunnelNetworkSettingsBuilder()
    private var coverage = TunnelCoverage.none
    private var networkAddresses: [String] = []
    private var lastSignature: NetworkSignature?
    private var isResolverHealthy = true
    private var isStopped = false
    private var activeReconnections = 0
    private var remainingRecoveryDelays = recoveryDelays
    private var delayedConnection: Task<Void, Never>?
    private var runningConnection: Task<Void, any Error>?

    init(
        interface: TunnelInterface, settings: SettingsStore, resolverStore: ResolverStore, reporter: TunnelStatusReporter
    ) {
        self.interface = interface
        self.settings = settings
        self.resolverStore = resolverStore
        self.reporter = reporter
    }

    func connect() async throws {
        await waitForRunningConnection()
        guard !isStopped else { throw CancellationError() }
        let task = Task {
            defer { runningConnection = nil }
            try await replaceSettings()
        }
        runningConnection = task
        try await task.value
    }

    func stop() {
        isStopped = true
        delayedConnection?.cancel()
        resolverStore.replace(with: FailoverResolver(transports: []))
    }

    func reloadConfiguration() async {
        await waitForRunningConnection()
        guard !isStopped else { return }
        applyResolvers()
        if selectCoverage() != coverage { scheduleConnection(after: .zero) }
    }

    func recoverAfterWake() {
        remainingRecoveryDelays = Self.recoveryDelays
        if needsRecovery { scheduleConnection(after: Self.networkSettleDelay) }
    }

    func handleHealthChange(isHealthy: Bool) {
        isResolverHealthy = isHealthy
        reporter.update { $0.isResolverHealthy = isHealthy }
        if isHealthy { remainingRecoveryDelays = Self.recoveryDelays } else { scheduleRecoveryIfNeeded() }
    }

    func handleNetworkChange(_ signature: NetworkSignature) {
        let previous = lastSignature
        lastSignature = signature
        reporter.update { $0.isNetworkUsable = signature.isUsable }
        let isChanged = previous.map { $0 != signature } ?? needsRecovery
        guard signature.isUsable && isChanged else { return }
        remainingRecoveryDelays = Self.recoveryDelays
        scheduleConnection(after: Self.networkSettleDelay)
    }

    private var needsRecovery: Bool { coverage != .filtering || !isResolverHealthy }

    private func waitForRunningConnection() async {
        while let runningConnection { _ = await runningConnection.result }
    }

    private func replaceSettings() async throws {
        reporter.update { $0.coverage = .none }
        try await apply(.none)
        let addresses = await findNetworkResolvers()
        guard !isStopped else { throw CancellationError() }
        networkAddresses = addresses
        reporter.update { $0.networkResolverCount = addresses.count }
        applyResolvers()
        try await apply(selectCoverage())
    }

    private func apply(_ selected: TunnelCoverage) async throws {
        guard !isStopped else { throw CancellationError() }
        try await interface.apply(settingsBuilder.makeSettings(for: selected))
        guard !isStopped else { throw CancellationError() }
        coverage = selected
        reporter.update { $0.coverage = selected }
    }

    private func applyResolvers() {
        let configuration = settings.loadConfiguration()
        resolverStore.replace(
            with: resolverFactory.makeResolver(
                settings: configuration.upstream, networkAddresses: networkAddresses,
                fallsBackToNetwork: configuration.fallsBackToNetworkResolver))
    }

    private func findNetworkResolvers() async -> [String] {
        for _ in 0..<Self.resolverAttempts {
            let addresses = resolverReader.readAddresses(excluding: settingsBuilder.serverAddresses)
            if !addresses.isEmpty { return addresses }
            try? await Task.sleep(for: Self.resolverRetryDelay)
        }
        return []
    }

    private func selectCoverage() -> TunnelCoverage {
        if networkAddresses.isEmpty && settings.loadConfiguration().upstream == .system { return .bypassing }
        return .filtering
    }

    private func scheduleConnection(after delay: Duration) {
        delayedConnection?.cancel()
        delayedConnection = Task {
            guard (try? await Task.sleep(for: delay)) != nil else { return }
            await reconnect()
        }
    }

    private func reconnect() async {
        changeActiveReconnections(by: 1)
        defer { changeActiveReconnections(by: -1) }
        do {
            try await connect()
        } catch {
            coverage = .bypassing
            reporter.update { $0.coverage = .bypassing }
        }
        if !Task.isCancelled { scheduleRecoveryIfNeeded() }
    }

    private func changeActiveReconnections(by change: Int) {
        activeReconnections += change
        if !isStopped { interface.setReasserting(activeReconnections > 0) }
    }

    private func scheduleRecoveryIfNeeded() {
        guard needsRecovery, !isStopped, lastSignature?.isUsable != false else { return }
        guard !remainingRecoveryDelays.isEmpty else { return }
        scheduleConnection(after: remainingRecoveryDelays.removeFirst())
    }
}
