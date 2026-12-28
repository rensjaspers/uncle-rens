import Foundation

public struct AppConfiguration: Codable, Hashable, Sendable {
    public static let defaultListIDs: Set<String> = ["hagezi-normal"]
    public static let retentionDayOptions = [1, 7, 30]

    public var hasCompletedOnboarding = false
    public var enabledListIDs = Self.defaultListIDs
    public var pausedListIDs: Set<String> = []
    public var customLists: [FilterListSource] = []
    public private(set) var removedListIDs: Set<String> = []
    public var userRules: [String] = []
    public var upstream = UpstreamSettings.system
    public var fallsBackToNetworkResolver = false
    public var isActivityLogEnabled = false
    public var retentionDays = 7
    public var inspectsCanonicalNames = true
    public var signalsLocalFiltering = true
    public var allowsPrivateRelay = false

    public init() {}

    public var hasBlockingSelection: Bool { !enabledListIDs.isEmpty || !userRules.isEmpty }

    public mutating func addCustomList(_ source: FilterListSource) {
        customLists.append(source)
        enabledListIDs.insert(source.id)
        removedListIDs.remove(source.id)
    }

    public mutating func removeCustomList(id: String) {
        customLists.removeAll { $0.id == id }
        enabledListIDs.remove(id)
        removedListIDs.insert(id)
    }

    public mutating func forgetRemovedLists(_ ids: Set<String>) { removedListIDs.subtract(ids) }

    public mutating func adopt(_ imported: AppConfiguration) {
        let previous = self
        self = imported
        hasCompletedOnboarding = previous.hasCompletedOnboarding
        keepImportedLists(of: previous)
        removedListIDs = previous.removedListIDs.union(previous.customLists.map(\.id)).subtracting(customLists.map(\.id))
    }

    private mutating func keepImportedLists(of previous: AppConfiguration) {
        let imported = previous.customLists.filter { $0.kind == .imported }
        customLists += imported
        enabledListIDs.formUnion(previous.enabledListIDs.intersection(imported.map(\.id)))
    }

    private enum CodingKeys: String, CodingKey {
        case hasCompletedOnboarding, enabledListIDs, pausedListIDs, customLists, removedListIDs
        case userRules, upstream
        case fallsBackToNetworkResolver, isActivityLogEnabled, retentionDays
        case inspectsCanonicalNames, signalsLocalFiltering, allowsPrivateRelay
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        try decodeGeneralSettings(from: values)
        try decodeFilterSettings(from: values)
        try decodeResolverSettings(from: values)
        try decodePrivacySettings(from: values)
    }

    private mutating func decodeGeneralSettings(from values: KeyedDecodingContainer<CodingKeys>) throws {
        hasCompletedOnboarding =
            try values.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? hasCompletedOnboarding
    }

    private mutating func decodeFilterSettings(from values: KeyedDecodingContainer<CodingKeys>) throws {
        enabledListIDs = try values.decodeIfPresent(Set<String>.self, forKey: .enabledListIDs) ?? enabledListIDs
        pausedListIDs = try values.decodeIfPresent(Set<String>.self, forKey: .pausedListIDs) ?? pausedListIDs
        customLists = try values.decodeIfPresent([FilterListSource].self, forKey: .customLists) ?? customLists
        removedListIDs = try values.decodeIfPresent(Set<String>.self, forKey: .removedListIDs) ?? removedListIDs
        userRules = try values.decodeIfPresent([String].self, forKey: .userRules) ?? userRules
        inspectsCanonicalNames =
            try values.decodeIfPresent(Bool.self, forKey: .inspectsCanonicalNames) ?? inspectsCanonicalNames
    }

    private mutating func decodeResolverSettings(from values: KeyedDecodingContainer<CodingKeys>) throws {
        upstream = try values.decodeIfPresent(UpstreamSettings.self, forKey: .upstream) ?? upstream
        fallsBackToNetworkResolver =
            try values.decodeIfPresent(Bool.self, forKey: .fallsBackToNetworkResolver) ?? fallsBackToNetworkResolver
    }

    private mutating func decodePrivacySettings(from values: KeyedDecodingContainer<CodingKeys>) throws {
        isActivityLogEnabled =
            try values.decodeIfPresent(Bool.self, forKey: .isActivityLogEnabled) ?? isActivityLogEnabled
        retentionDays = try values.decodeIfPresent(Int.self, forKey: .retentionDays) ?? retentionDays
        signalsLocalFiltering =
            try values.decodeIfPresent(Bool.self, forKey: .signalsLocalFiltering) ?? signalsLocalFiltering
        allowsPrivateRelay = try values.decodeIfPresent(Bool.self, forKey: .allowsPrivateRelay) ?? allowsPrivateRelay
    }
}
