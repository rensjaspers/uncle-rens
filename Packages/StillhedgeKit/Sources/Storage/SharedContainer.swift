import Foundation

public struct SharedContainer: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    #if canImport(Darwin)
        public init?(appGroupID: String) {
            guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
                return nil
            }
            root = url.appending(path: "Stillhedge", directoryHint: .isDirectory)
        }
    #endif

    public var configurationURL: URL { root.appendingPathComponent("configuration.json") }
    public var pauseURL: URL { root.appendingPathComponent("pause.json") }
    public var statusURL: URL { root.appendingPathComponent("status.json") }
    public var statisticsURL: URL { root.appendingPathComponent("statistics.json") }
    public var listStatesURL: URL { root.appendingPathComponent("lists.json") }
    public var activeGenerationURL: URL { root.appendingPathComponent("active-generation.json") }
    public var userRulesURL: URL { root.appendingPathComponent("user-rules.swdb") }
    public var essentialRulesURL: URL { root.appendingPathComponent("essential-rules.swdb") }
    public var activityDirectory: URL { root.appendingPathComponent("Activity", isDirectory: true) }
    public var listsDirectory: URL { root.appendingPathComponent("Lists", isDirectory: true) }
    public var generationsDirectory: URL { root.appendingPathComponent("Generations", isDirectory: true) }

    public func prepare() throws {
        for directory in [root, activityDirectory, listsDirectory, generationsDirectory] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try excludeFromBackup(listsDirectory)
        try excludeFromBackup(generationsDirectory)
        try excludeFromBackup(activityDirectory)
    }

    private func excludeFromBackup(_ url: URL) throws {
        #if canImport(Darwin)
            var url = url
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try url.setResourceValues(values)
        #endif
    }
}
