import Foundation

public struct FilterListSource: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable {
        case builtIn
        case remote
        case imported
    }

    private static let customPrefix = "custom-"

    public let id: String
    public var name: String
    public let kind: Kind
    public let urls: [URL]
    public let homepage: URL?
    public let license: String?

    public init(id: String, name: String, kind: Kind, urls: [URL], homepage: URL? = nil, license: String? = nil) {
        self.id = id
        self.name = name
        self.kind = kind
        self.urls = urls
        self.homepage = homepage
        self.license = license
    }

    public static func makeCustomID() -> String { customPrefix + UUID().uuidString }

    public static func isCustomID(_ id: String) -> Bool {
        id.hasPrefix(customPrefix) && UUID(uuidString: String(id.dropFirst(customPrefix.count))) != nil
    }
}
