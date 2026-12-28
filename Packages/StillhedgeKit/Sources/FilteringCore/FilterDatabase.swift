import Foundation
import SharedModels

public final class FilterDatabase: Sendable {
    private static let dot = UInt8(ascii: ".")

    private let file: MappedFile
    private let layout: DatabaseLayout
    private let listIDs: [String]
    private let wildcardMatcher = WildcardMatcher()

    public init(contentsOf url: URL) throws(FilterDatabaseError) {
        file = try MappedFile(url: url)
        layout = try DatabaseLayout(validating: file.bytes)
        let checksum = layout.computeChecksum(of: file.bytes)
        guard checksum == file.bytes.readUInt64(at: DatabaseLayout.checksumOffset) else { throw .checksumMismatch }
        listIDs = Self.readListIDs(from: file.bytes, layout: layout)
        guard listIDs.count == layout.listCount else { throw .corrupted }
    }

    public var ruleCount: Int { layout.entryCount }
    public var fileSize: Int { file.bytes.count }

    public func findMatch(for hostname: String, preferring preference: MatchPreference) -> RuleMatch? {
        var hostname = hostname
        return hostname.withUTF8 { findMatch(forName: UnsafeRawBufferPointer($0), preferring: preference) }
    }

    public func findMatch(forName name: UnsafeRawBufferPointer, preferring preference: MatchPreference) -> RuleMatch? {
        var best = BestCandidate(preference: preference)
        var hasher = SuffixHasher()
        collectCandidates(hash: hasher.finish(), suffixLength: 0, name: name, into: &best)
        for (length, byte) in name.reversed().enumerated() {
            if byte == Self.dot { collectCandidates(hash: hasher.finish(), suffixLength: length, name: name, into: &best) }
            hasher.absorb(byte)
        }
        collectCandidates(hash: hasher.finish(), suffixLength: name.count, name: name, into: &best)
        return best.candidate.flatMap(makeMatch)
    }

    private func collectCandidates(
        hash: UInt64, suffixLength: Int, name: UnsafeRawBufferPointer, into best: inout BestCandidate
    ) {
        let bucket = Int(hash & UInt64(layout.bucketCount - 1))
        let fingerprint = UInt32(truncatingIfNeeded: hash >> 32)
        let first = Int(file.bytes.readUInt32(at: DatabaseLayout.headerSize + bucket * 4))
        let end = Int(file.bytes.readUInt32(at: DatabaseLayout.headerSize + (bucket + 1) * 4))
        guard first <= end, end <= layout.entryCount else { return }
        for index in first..<end where readFingerprint(at: index) == fingerprint {
            let entry = readEntry(at: index)
            if matches(entry, name: name, suffixLength: suffixLength) { best.consider(entry) }
        }
    }

    private func readFingerprint(at index: Int) -> UInt32 {
        file.bytes.readUInt32(at: layout.entriesOffset + index * DatabaseLayout.entrySize)
    }

    private func readEntry(at index: Int) -> DatabaseEntry {
        let offset = layout.entriesOffset + index * DatabaseLayout.entrySize
        return DatabaseEntry(
            pattern: readPattern(at: Int(file.bytes.readUInt32(at: offset + 4))),
            listIndex: Int(file.bytes.readUInt16(at: offset + 8)),
            flags: RuleFlags(rawValue: file.bytes[offset + 10])
        )
    }

    private func readPattern(at stringOffset: Int) -> UnsafeRawBufferPointer {
        let start = layout.stringsOffset + stringOffset
        guard start < file.bytes.count else { return UnsafeRawBufferPointer(start: nil, count: 0) }
        let end = start + 1 + Int(file.bytes[start])
        guard end <= file.bytes.count else { return UnsafeRawBufferPointer(start: nil, count: 0) }
        return UnsafeRawBufferPointer(rebasing: file.bytes[(start + 1)..<end])
    }

    private func matches(_ entry: DatabaseEntry, name: UnsafeRawBufferPointer, suffixLength: Int) -> Bool {
        switch entry.flags.scope {
        case .exact: suffixLength == name.count && isSuffix(entry.pattern, of: name)
        case .subtree: suffixLength == entry.pattern.count && isSuffix(entry.pattern, of: name)
        case .subdomains: entry.pattern.count < name.count && isSuffix(entry.pattern, of: name)
        case .wildcard: wildcardMatcher.matches(pattern: entry.pattern, name: name)
        case .anchoredWildcard: wildcardMatcher.matchesAtLabelBoundary(pattern: entry.pattern, name: name)
        case nil: false
        }
    }

    private func isSuffix(_ pattern: UnsafeRawBufferPointer, of name: UnsafeRawBufferPointer) -> Bool {
        guard !pattern.isEmpty, pattern.count <= name.count else { return false }
        return name.suffix(pattern.count).elementsEqual(pattern)
    }

    private func makeMatch(from entry: DatabaseEntry) -> RuleMatch? {
        guard let scope = entry.flags.scope, listIDs.indices.contains(entry.listIndex) else { return nil }
        let rule = FilterRule(
            pattern: String(decoding: entry.pattern, as: UTF8.self), scope: scope,
            action: entry.flags.action, isImportant: entry.flags.isImportant
        )
        return RuleMatch(rule: rule, listID: listIDs[entry.listIndex])
    }

    private static func readListIDs(from bytes: UnsafeRawBufferPointer, layout: DatabaseLayout) -> [String] {
        var offset = layout.stringsOffset
        var listIDs: [String] = []
        while listIDs.count < layout.listCount, offset < bytes.count {
            let end = offset + 1 + Int(bytes[offset])
            guard end <= bytes.count else { return [] }
            listIDs.append(String(decoding: bytes[(offset + 1)..<end], as: UTF8.self))
            offset = end
        }
        return listIDs
    }
}
