import DNSCore
import FilterListManager
import FilteringCore
import Foundation
import SharedModels
import Storage

actor TunnelController {
    private let interface: TunnelInterface
    private let settings: SettingsStore
    private let engineLoader: EngineLoader
    private let recorder: ActivityRecorder
    private let probeVerifier: BlockingProbeVerifier
    private let reporter: TunnelStatusReporter
    private let connector: TunnelConnector
    private let pipeline: PacketPipeline
    private let policyStore = FilterPolicyStore()
    private let resolver: HealthMonitoringResolver
    private let resolverStore = ResolverStore()
    private var backgroundTasks: [Task<Void, Never>] = []
    private var isStopped = false

    init(interface: TunnelInterface, container: SharedContainer) {
        self.interface = interface
        resolver = HealthMonitoringResolver(resolver: resolverStore)
        settings = SettingsStore(container: container)
        reporter = TunnelStatusReporter(settings: settings)
        engineLoader = EngineLoader(container: container)
        recorder = ActivityRecorder(container: container)
        probeVerifier = BlockingProbeVerifier(recorder: recorder)
        connector = TunnelConnector(
            interface: interface, settings: settings, resolverStore: resolverStore, reporter: reporter)
        pipeline = Self.makePipeline(
            handler: QueryHandler(policyStore: policyStore, resolver: resolver, recorder: probeVerifier))
    }

    private static func makePipeline(handler: QueryHandler) -> PacketPipeline {
        PacketPipeline(
            handler: handler,
            serverAddresses: TunnelNetworkSettingsBuilder().serverAddressBytes,
            maximumPacketSize: TunnelNetworkSettingsBuilder.maximumPacketSize)
    }

    func start() async throws {
        loadFilters()
        await applyConfiguration()
        try await connector.connect()
        guard !isStopped else { throw CancellationError() }
        startReadingPackets()
        startObservingHealth()
        startObservingNetwork()
    }

    func stop() async {
        isStopped = true
        await pipeline.stop()
        await connector.stop()
        backgroundTasks.forEach { $0.cancel() }
        await recorder.finish()
        reporter.update { $0.isStopped = true }
    }

    func prepareForSleep() async {
        await recorder.flush()
    }

    func recoverAfterWake() async {
        applyPause()
        await connector.recoverAfterWake()
    }

    func applyPause() {
        let pause = settings.loadPause(at: .now)
        policyStore.update { $0.pause = pause }
    }

    func reloadAll() async {
        loadFilters()
        await reloadConfiguration()
    }

    func handle(_ command: TunnelCommand) async throws {
        switch command {
        case .reloadConfiguration: await reloadConfiguration()
        case .reloadFilters: loadFilters()
        case .flushActivity: await recorder.flush()
        case .clearActivity: try await recorder.clear()
        case .confirmBlockingProbe(let hostname): try await probeVerifier.confirm(hostname)
        }
    }

    private func reloadConfiguration() async {
        await applyConfiguration()
        await connector.reloadConfiguration()
    }

    private func loadFilters() {
        let loaded = engineLoader.load()
        policyStore.update { $0.engine = loaded.engine }
        reporter.update {
            $0.ruleCount = loaded.engine.ruleCount
            $0.generationID = loaded.generationID
        }
    }

    private func applyConfiguration() async {
        let configuration = settings.loadConfiguration()
        applyPause()
        policyStore.update { policy in
            policy.inspectsCanonicalNames = configuration.inspectsCanonicalNames
            policy.signalsLocalFiltering = configuration.signalsLocalFiltering
            policy.allowsPrivateRelay = configuration.allowsPrivateRelay
            policy.requiredHostnames = Set([configuration.upstream.bootstrapHostname].compactMap { $0 })
        }
        await recorder.reloadSettings()
    }

    private func startReadingPackets() {
        let task = Task { [interface, pipeline] in
            await withDiscardingTaskGroup { group in
                while !Task.isCancelled {
                    for packet in await interface.readPackets() {
                        group.addTask { await pipeline.process([UInt8](packet), reply: interface.write) }
                    }
                }
            }
        }
        backgroundTasks.append(task)
    }

    private func startObservingHealth() {
        let task = Task { [connector, healthChanges = resolver.healthChanges] in
            for await isHealthy in healthChanges { await connector.handleHealthChange(isHealthy: isHealthy) }
        }
        backgroundTasks.append(task)
    }

    private func startObservingNetwork() {
        let task = Task { [connector] in
            for await signature in NetworkPathObserver().observeChanges() {
                await connector.handleNetworkChange(signature)
            }
        }
        backgroundTasks.append(task)
    }
}
