import Foundation
import SharedModels

public struct ConfigurationArchive: Sendable {
    public enum ArchiveError: Error, Equatable {
        case unreadable
        case newerVersion
        case invalidContents
    }

    private struct Envelope: Codable {
        let format: String
        let version: Int
        let configuration: AppConfiguration
    }

    private static let format = "stillhedge-configuration"
    private static let version = 1
    private static let maximumSize = 5_000_000

    private let ruleEditor = UserRuleEditor()
    private let addressParser = UpstreamAddressParser()
    private let catalog = FilterListCatalog()

    public init() {}

    public func export(_ configuration: AppConfiguration) throws -> Data {
        var portable = configuration
        portable.customLists.removeAll { $0.kind == .imported }
        portable.forgetRemovedLists(portable.removedListIDs)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(
            Envelope(format: Self.format, version: Self.version, configuration: portable))
    }

    public func restore(from data: Data) throws -> AppConfiguration {
        guard data.count <= Self.maximumSize, let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
            envelope.format == Self.format
        else { throw ArchiveError.unreadable }
        guard envelope.version <= Self.version else { throw ArchiveError.newerVersion }
        return try sanitize(envelope.configuration)
    }

    private func sanitize(_ configuration: AppConfiguration) throws -> AppConfiguration {
        var sanitized = configuration
        sanitized.customLists = configuration.customLists.filter(isImportable)
        sanitized.userRules = configuration.userRules.compactMap { try? ruleEditor.normalizeInput($0).get() }
        guard sanitized.userRules.count == configuration.userRules.count else { throw ArchiveError.invalidContents }
        guard hasDistinctLists(sanitized), hasUsableResolver(sanitized) else { throw ArchiveError.invalidContents }
        sanitized.enabledListIDs = findKnownListIDs(in: sanitized)
        sanitized.pausedListIDs.formIntersection(catalog.builtInLists.map(\.id))
        if !AppConfiguration.retentionDayOptions.contains(sanitized.retentionDays) { sanitized.retentionDays = 7 }
        return sanitized
    }

    private func hasDistinctLists(_ configuration: AppConfiguration) -> Bool {
        let ids = configuration.customLists.map(\.id)
        return Set(ids).count == ids.count && ids.allSatisfy(FilterListSource.isCustomID)
    }

    private func hasUsableResolver(_ configuration: AppConfiguration) -> Bool {
        addressParser.parse(addressParser.format(configuration.upstream)) == configuration.upstream
    }

    private func findKnownListIDs(in configuration: AppConfiguration) -> Set<String> {
        configuration.enabledListIDs.intersection(catalog.findSources(for: configuration).map(\.id))
    }

    private func isImportable(_ source: FilterListSource) -> Bool {
        source.kind == .remote && !source.urls.isEmpty && source.urls.allSatisfy { $0.scheme == "https" }
    }
}
