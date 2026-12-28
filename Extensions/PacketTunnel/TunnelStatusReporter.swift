import Foundation
import SharedModels
import Storage
import Synchronization

final class TunnelStatusReporter: Sendable {
    struct State: Equatable {
        var coverage = TunnelCoverage.none
        var isNetworkUsable = true
        var isResolverHealthy = true
        var isStopped = false
        var ruleCount = 0
        var networkResolverCount = 0
        var generationID: String?

        var condition: TunnelStatus.Condition {
            if isStopped { return .stopped }
            if !isNetworkUsable { return .waitingForNetwork }
            if coverage == .none { return .connecting }
            if coverage == .bypassing { return .bypassing }
            if !isResolverHealthy { return .resolverUnreachable }
            if ruleCount == 0 { return .missingFilters }
            return .filtering
        }
    }

    private struct Record {
        var current = State()
        var published = State()
    }

    private let settings: SettingsStore
    private let signal = SharedSignal(.status)
    private let widgetRefresher = WidgetRefresher()
    private let record = Mutex(Record())

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func update(_ change: @Sendable (inout State) -> Void) {
        let (previous, published) = record.withLock { record -> (State, State) in
            let previous = record.published
            change(&record.current)
            publish(&record)
            return (previous, record.published)
        }
        if published != previous { signal.send() }
        if published.condition != previous.condition && published.condition != .connecting { widgetRefresher.refresh() }
    }

    private func publish(_ record: inout Record) {
        guard record.current != record.published else { return }
        guard (try? settings.saveStatus(makeStatus(from: record.current))) != nil else { return }
        record.published = record.current
    }

    private func makeStatus(from state: State) -> TunnelStatus {
        TunnelStatus(
            condition: state.condition, updatedAt: .now, ruleCount: state.ruleCount,
            networkResolverCount: state.networkResolverCount, generationID: state.generationID)
    }
}
