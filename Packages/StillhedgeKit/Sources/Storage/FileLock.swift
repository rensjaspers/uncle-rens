import Foundation

public struct FileLock: Sendable {
    private let url: URL

    public init(protecting url: URL) {
        self.url = url.appendingPathExtension("lock")
    }

    public func perform<Value>(_ operation: () throws -> Value) throws -> Value {
        let descriptor = open(url.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX) == 0 else { throw CocoaError(.fileLocking) }
        defer { flock(descriptor, LOCK_UN) }
        return try operation()
    }
}
