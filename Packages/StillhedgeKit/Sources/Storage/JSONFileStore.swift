import Foundation

public struct JSONFileStore<Value: Codable & Sendable>: Sendable {
    private let url: URL
    private let lock: FileLock
    private let writer = FileWriter()

    public init(url: URL) {
        self.url = url
        lock = FileLock(protecting: url)
    }

    public func load() -> Value? {
        try? read()
    }

    public func read() throws -> Value? {
        guard let data = try readData() else { return nil }
        return try JSONDecoder().decode(Value.self, from: data)
    }

    private func readData() throws -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try Data(contentsOf: url)
    }

    public func save(_ value: Value) throws {
        try lock.perform { try write(value) }
    }

    public func update(defaultValue: Value, _ change: (inout Value) throws -> Void) throws -> Value {
        try lock.perform {
            var value = defaultValue
            if let data = try readData(), let stored = try? JSONDecoder().decode(Value.self, from: data) { value = stored }
            try change(&value)
            try write(value)
            return value
        }
    }

    public func remove() throws {
        try lock.perform {
            guard FileManager.default.fileExists(atPath: url.path) else { return }
            try FileManager.default.removeItem(at: url)
        }
    }

    private func write(_ value: Value) throws {
        try writer.write(JSONEncoder().encode(value), to: url, protection: .availableAfterBoot)
    }
}
