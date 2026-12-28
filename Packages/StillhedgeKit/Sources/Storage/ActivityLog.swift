import Foundation
import SharedModels

public struct ActivityLog: Sendable {
    private static let maximumSegmentSize = 1_000_000
    private static let maximumSegmentCount = 20
    private static let segmentExtension = "jsonl"
    private static let secondsPerDay = 86_400.0

    private let directory: URL
    private let lock: FileLock
    private let writer = FileWriter()

    public init(container: SharedContainer) {
        directory = container.activityDirectory
        lock = FileLock(protecting: container.activityDirectory)
    }

    public func append(_ events: [ActivityEvent]) throws {
        guard let first = events.first else { return }
        let lines = try encodeLines(events)
        try lock.perform { try write(lines, startingAt: first.date) }
    }

    private func write(_ lines: Data, startingAt date: Date) throws {
        let segment = try findWritableSegment(at: date) ?? createSegment(at: date)
        let handle = try FileHandle(forWritingTo: segment)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: lines)
    }

    private func encodeLines(_ events: [ActivityEvent]) throws -> Data {
        var lines = Data()
        for event in events {
            lines.append(try JSONEncoder().encode(event))
            lines.append(UInt8(ascii: "\n"))
        }
        return lines
    }

    public func readEvents(limit: Int, retentionDays: Int, now: Date) -> [ActivityEvent] {
        let oldest = findOldestDate(retentionDays: retentionDays, now: now)
        var events: [ActivityEvent] = []
        for segment in ((try? listSegments()) ?? []).reversed() where events.count < limit {
            events += readEvents(in: segment).reversed().filter { $0.date >= oldest }
        }
        return Array(events.prefix(limit))
    }

    public func removeExpired(retentionDays: Int, now: Date) throws {
        let oldest = findOldestDate(retentionDays: retentionDays, now: now)
        try lock.perform {
            try removeSurplusSegments()
            for segment in try listSegments() where readStartDate(of: segment) < oldest {
                try removeEvents(before: oldest, in: segment)
            }
        }
    }

    private func findOldestDate(retentionDays: Int, now: Date) -> Date {
        now.addingTimeInterval(-Double(retentionDays) * Self.secondsPerDay)
    }

    private func removeSurplusSegments() throws {
        let segments = try listSegments()
        for segment in segments.prefix(max(0, segments.count - Self.maximumSegmentCount)) {
            try FileManager.default.removeItem(at: segment)
        }
    }

    private func removeEvents(before oldest: Date, in segment: URL) throws {
        let events = readEvents(in: segment)
        let retained = events.filter { $0.date >= oldest }
        if retained.isEmpty { return try FileManager.default.removeItem(at: segment) }
        guard retained.count < events.count else { return }
        try writer.write(encodeLines(retained), to: segment, protection: .afterFirstUnlock)
    }

    private func readStartDate(of segment: URL) -> Date {
        let milliseconds = Double(segment.deletingPathExtension().lastPathComponent) ?? 0
        return Date(timeIntervalSince1970: milliseconds / 1000)
    }

    public func removeAll() throws {
        try lock.perform {
            for segment in try listSegments() { try FileManager.default.removeItem(at: segment) }
        }
    }

    private func readEvents(in segment: URL) -> [ActivityEvent] {
        guard let data = try? Data(contentsOf: segment) else { return [] }
        let decoder = JSONDecoder()
        return data.split(separator: UInt8(ascii: "\n")).compactMap { try? decoder.decode(ActivityEvent.self, from: $0) }
    }

    private func findWritableSegment(at date: Date) throws -> URL? {
        guard let latest = try listSegments().last else { return nil }
        guard (0..<Self.secondsPerDay).contains(date.timeIntervalSince(readStartDate(of: latest))) else { return nil }
        let size = try FileManager.default.attributesOfItem(atPath: latest.path)[.size] as? Int ?? 0
        if size >= Self.maximumSegmentSize { return nil }
        return latest
    }

    private func createSegment(at date: Date) throws -> URL {
        let milliseconds = String(Int(date.timeIntervalSince1970 * 1000))
        let name = String(repeating: "0", count: max(0, 15 - milliseconds.count)) + milliseconds
        let url = directory.appendingPathComponent(name).appendingPathExtension(Self.segmentExtension)
        try writer.write(Data(), to: url, protection: .afterFirstUnlock)
        return url
    }

    private func listSegments() throws -> [URL] {
        let contents = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        return contents.filter { $0.pathExtension == Self.segmentExtension }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
