import FilterListManager
import Foundation
import Observation
import SharedModels

@MainActor @Observable
final class FilterListsModel {
    private static let staleInterval = 86_400.0

    private(set) var states: [String: FilterListState] = [:]
    private(set) var generations = GenerationIndex()
    private var runningUpdateCount = 0
    var failure: OperationFailure?

    @ObservationIgnored let catalog = FilterListCatalog()
    @ObservationIgnored private let updateService: FilterUpdateService
    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let tunnel: any TunnelManaging
    @ObservationIgnored private let ruleEditor = UserRuleEditor()

    init(
        updateService: FilterUpdateService, settings: SettingsModel, tunnel: any TunnelManaging
    ) {
        self.updateService = updateService
        self.settings = settings
        self.tunnel = tunnel
    }

    var sources: [FilterListSource] { catalog.findSources(for: settings.configuration) }

    var isUpdating: Bool { runningUpdateCount > 0 }

    var hasMissingList: Bool { failedListIDs.contains { !activeListIDs.contains($0) } }

    var hasOutdatedList: Bool { failedListIDs.contains { activeListIDs.contains($0) } }

    var lastCheckedAt: Date? {
        settings.configuration.enabledListIDs.compactMap { states[$0]?.lastCheckedAt }.min()
    }

    func refresh() async {
        states = await updateService.loadStates()
        generations = await updateService.loadGenerations()
    }

    func prepareForFirstUse() async throws {
        try await updateService.compileUserRules()
        await refresh()
        guard generations.active == nil else { return }
        let summary = try await runUpdate(isUserInitiated: true)
        if generations.active == nil { throw summary.failures.values.first ?? FilterListFailure.unreachable }
    }

    func updateIfStale() async {
        guard settings.configuration.hasCompletedOnboarding, isStale else { return }
        _ = await updateAutomatically()
    }

    func updateAutomatically() async -> Bool {
        let summary = try? await runUpdate(isUserInitiated: false)
        await refresh()
        return summary?.failures.isEmpty == true
    }

    func updateNow() async {
        await perform {
            let summary = try await self.runUpdate(isUserInitiated: true)
            if let failure = summary.failures.values.first { throw failure }
        }
    }

    func setEnabled(_ isEnabled: Bool, listID: String) async {
        guard sources.contains(where: { $0.id == listID }) else { return }
        await settings.update { configuration in
            if isEnabled { configuration.enabledListIDs.insert(listID) } else { configuration.enabledListIDs.remove(listID) }
        }
        await updateNow()
    }

    func applySelection() async {
        await perform { try await self.activateCompiledFilters() }
    }

    func addRemoteList(name: String, address: String) async -> Bool {
        guard let url = URL(string: address), url.scheme == "https", url.host() != nil else {
            failure = OperationFailure(error: FilterListFailure.insecureAddress)
            return false
        }
        let source = FilterListSource(id: FilterListSource.makeCustomID(), name: name, kind: .remote, urls: [url])
        await addCustomList(source)
        await updateNow()
        if generations.active?.contents.contains(where: { $0.listID == source.id }) == true { return true }
        await removeList(source)
        return false
    }

    func importList(from url: URL) async {
        await perform {
            let source = try await self.updateService.importList(
                try SecurityScopedFileReader().read(url), name: url.deletingPathExtension().lastPathComponent)
            await self.addCustomList(source)
            try await self.activateCompiledFilters()
        }
    }

    @discardableResult
    func removeList(_ source: FilterListSource) async -> Bool {
        await perform {
            try await self.forget(source)
            try await self.reloadTunnel { _ = try await self.updateService.finishInterruptedChange() }
        }
    }

    private func forget(_ source: FilterListSource) async throws {
        await settings.update { $0.removeCustomList(id: source.id) }
        if sources.contains(source) { throw CocoaError(.fileWriteUnknown) }
    }

    func restoreGeneration(_ id: String) async {
        await perform {
            defer { self.settings.reload() }
            try await self.reloadTunnel { try await self.updateService.restoreGeneration(id: id) }
        }
    }

    func addUserRule(_ text: String) async -> UnsupportedRuleReason? {
        switch ruleEditor.normalizeInput(text) {
        case .success(let rule):
            await saveUserRules(ruleEditor.add(rule, to: settings.configuration.userRules))
            return nil
        case .failure(let reason):
            return reason
        }
    }

    func setAction(_ action: RuleAction, for hostname: String) async {
        guard let rule = ruleEditor.makeRule(for: hostname, action: action) else { return }
        await saveUserRules(ruleEditor.add(rule, to: settings.configuration.userRules))
    }

    func removeUserRules(at offsets: IndexSet) async {
        var rules = settings.configuration.userRules
        rules.remove(atOffsets: offsets)
        await saveUserRules(rules)
    }

    func finishInterruptedChanges() async {
        _ = try? await updateService.finishInterruptedChange()
        try? await applyUserRules()
        await refresh()
    }

    func applyReplacedConfiguration() async {
        await perform { try await self.applyUserRules() }
        await updateNow()
        await perform {
            try await self.reloadTunnel { _ = try await self.updateService.finishInterruptedChange() }
        }
    }

    private var failedListIDs: [String] {
        settings.configuration.enabledListIDs.filter { states[$0]?.lastFailure != nil }
    }

    var activeListIDs: Set<String> { Set((generations.active?.contents ?? []).map(\.listID)) }

    private var isStale: Bool {
        guard let lastCheckedAt else { return true }
        return Date.now.timeIntervalSince(lastCheckedAt) > Self.staleInterval
    }

    private func addCustomList(_ source: FilterListSource) async {
        await settings.update { $0.addCustomList(source) }
    }

    private func applyUserRules() async throws {
        try await reloadTunnel { try await self.updateService.compileUserRules() }
    }

    private func reloadTunnel(after change: () async throws -> Void) async throws {
        do {
            try await change()
        } catch {
            await tunnel.send(.reloadFilters)
            throw error
        }
        await tunnel.send(.reloadFilters)
    }

    private func saveUserRules(_ rules: [String]) async {
        await settings.update { $0.userRules = rules }
        await perform { try await self.applyUserRules() }
    }

    private func runUpdate(isUserInitiated: Bool) async throws -> UpdateSummary {
        runningUpdateCount += 1
        defer { runningUpdateCount -= 1 }
        let summary = try await updateService.update(isUserInitiated: isUserInitiated)
        if summary.didActivateFilters { await tunnel.send(.reloadFilters) }
        await refresh()
        return summary
    }

    private func activateCompiledFilters() async throws {
        try await reloadTunnel { try await self.updateService.recompile() }
    }

    @discardableResult
    private func perform(_ operation: @escaping () async throws -> Void) async -> Bool {
        do {
            try await operation()
            await refresh()
            return true
        } catch {
            if !(error is CancellationError) { failure = OperationFailure(error: error) }
            await refresh()
            return false
        }
    }
}
