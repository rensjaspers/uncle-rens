import Foundation
import Storage

public struct ListFileStore: Sendable {
    private let directory: URL
    private let writer = FileWriter()

    public init(container: SharedContainer) {
        directory = container.listsDirectory
    }

    public func save(_ data: Data, forListID id: String) throws {
        try writer.write(data, to: makeURL(forListID: id), protection: .availableAfterBoot)
    }

    public func load(listID id: String) throws -> String {
        try String(contentsOf: makeURL(forListID: id), encoding: .utf8)
    }

    public func contains(listID id: String) -> Bool {
        FileManager.default.fileExists(atPath: makeURL(forListID: id).path)
    }

    public func remove(listID id: String) throws {
        guard contains(listID: id) else { return }
        try FileManager.default.removeItem(at: makeURL(forListID: id))
    }

    private func makeURL(forListID id: String) -> URL {
        let safeName = id.unicodeScalars.map { scalar in
            guard scalar.isASCII, scalar.properties.isAlphabetic || scalar.properties.numericType != nil else { return "-" }
            return String(scalar)
        }
        return directory.appendingPathComponent(safeName.joined()).appendingPathExtension("txt")
    }
}
