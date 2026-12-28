import Foundation
import SharedModels

struct SecurityScopedFileReader {
    private static let maximumByteCount = 32_000_000

    func read(_ url: URL) throws -> Data {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped { url.stopAccessingSecurityScopedResource() }
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: Self.maximumByteCount + 1) ?? Data()
        guard data.count <= Self.maximumByteCount else { throw FilterListFailure.tooLarge }
        return data
    }
}
