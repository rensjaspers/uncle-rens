import Foundation
import Observation
import SharedModels
import Storage

enum ProtectionState: Hashable {
    case off
    case turningOn
    case on
    case paused(until: Date?)
    case waitingForNetwork
    case notFiltering
    case nothingSelected
    case resolverUnreachable
    case replacedByOtherVPN

    static let examples: [ProtectionState] = [
        .off, .turningOn, .on, .paused(until: .distantFuture), .paused(until: nil), .waitingForNetwork, .notFiltering,
        .nothingSelected, .resolverUnreachable, .replacedByOtherVPN
    ]
}

@MainActor @Observable
final class ProtectionModel {
    private var tunnelState = ProtectionState.off
    private(set) var blockedToday = 0
    private(set) var isBusy = false
    var failure: OperationFailure?

    @ObservationIgnored private let tunnel: any TunnelManaging
    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let filters: FilterListsModel
    @ObservationIgnored private let store: SettingsStore
    @ObservationIgnored private let pauseController: PauseController
    @ObservationIgnored private let snapshotReader: ProtectionSnapshotReader
    @ObservationIgnored private let widgetRefresher = WidgetRefresher()

    init(
        tunnel: any TunnelManaging, settings: SettingsModel, filters: FilterListsModel, store: SettingsStore,
        pauseController: PauseController, snapshotReader: ProtectionSnapshotReader
    ) {
        self.tunnel = tunnel
        self.settings = settings
        self.filters = filters
        self.store = store
        self.pauseController = pauseController
        self.snapshotReader = snapshotReader
    }

    var state: ProtectionState {
        if [.on, .notFiltering].contains(tunnelState) && !settings.configuration.hasBlockingSelection { return .nothingSelected }
        return tunnelState
    }

    func observeTunnel() async {
        for await _ in tunnel.observeChanges() { updateState() }
    }

    func observeSignals() async {
        async let pauses: Void = observe(.pause)
        async let statuses: Void = observe(.status)
        _ = await (pauses, statuses)
    }

    func waitForPauseEnd() async {
        guard case .paused(let end?) = state else { return }
        guard (try? await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)))) != nil else { return }
        updateState()
        widgetRefresher.refresh()
    }

    func refresh() async {
        try? await tunnel.refresh()
        updateState()
    }

    func updateState() {
        blockedToday = snapshotReader.read(at: .now).blockedToday
        tunnelState = determineState()
    }

    func enable() async {
        await perform {
            try self.pauseController.resume()
            try await self.filters.prepareForFirstUse()
            try await self.tunnel.enable()
        }
        widgetRefresher.refresh()
    }

    func disable() async {
        await perform { try await self.tunnel.disable() }
        widgetRefresher.refresh()
    }

    func pause(for duration: PauseDuration) async {
        await perform { try self.pauseController.pause(for: duration) }
        widgetRefresher.refresh()
    }

    func resume() async {
        await perform { try self.pauseController.resume() }
        widgetRefresher.refresh()
    }

    private func observe(_ kind: SharedSignal.Kind) async {
        for await _ in SharedSignal(kind).observeChanges() { updateState() }
    }

    private func perform(_ operation: @escaping () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await operation()
        } catch {
            failure = OperationFailure(error: error)
        }
        await refresh()
    }

    private func determineState() -> ProtectionState {
        switch tunnel.connection {
        case .notInstalled, .disconnected, .disconnecting: return .off
        case .disabledBySystem: return .replacedByOtherVPN
        case .connecting: return .turningOn
        case .connected: return determineConnectedState()
        }
    }

    private func determineConnectedState() -> ProtectionState {
        if let pause = store.loadPause(at: .now) { return .paused(until: pause.end) }
        switch store.loadStatus()?.condition {
        case .waitingForNetwork: return .waitingForNetwork
        case .missingFilters, .bypassing: return .notFiltering
        case .resolverUnreachable: return .resolverUnreachable
        case .filtering: return .on
        case .stopped, .connecting, nil: return .turningOn
        }
    }
}
