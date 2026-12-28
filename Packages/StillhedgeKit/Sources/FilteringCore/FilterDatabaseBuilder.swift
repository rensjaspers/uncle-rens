import Foundation
import SharedModels

public struct FilterDatabaseBuilder: Sendable {
    public static let maximumRuleCount = 2_000_000
    private static let pairwiseLimit = 8
    private static let excludedBit: UInt8 = 0b0010_0000
    private static let star = UInt8(ascii: "*")
    private static let dot = UInt8(ascii: ".")

    private let hasher = SuffixHasher()
    private var listIDs: [String] = []
    private var patterns: [UInt8] = []
    private var records: [Record] = []

    public init() {}

    public var recordCount: Int { records.count }

    public mutating func addList(id: String) -> UInt16 {
        listIDs.append(id)
        return UInt16(listIDs.count - 1)
    }

    public mutating func append(_ rule: FilterRule, listIndex: UInt16) {
        appendRecord(rule, listIndex: listIndex, flags: RuleFlags(rule: rule).rawValue)
    }

    public mutating func exclude(_ rule: FilterRule, listIndex: UInt16) {
        appendRecord(rule, listIndex: listIndex, flags: RuleFlags(rule: rule).rawValue | Self.excludedBit)
    }

    public func build() throws(FilterDatabaseError) -> Data {
        guard records.count <= Self.maximumRuleCount else { throw .tooLarge }
        let bucketCount = computeBucketCount()
        let ordered = sortRecordsByBucket(bucketCount: bucketCount)
        var writer = DatabaseWriter(bucketCount: bucketCount, listIDs: listIDs)
        for bucket in 0..<bucketCount {
            writeBucket(ordered.records[ordered.offsets[bucket]..<ordered.offsets[bucket + 1]], to: &writer)
        }
        return writer.finish()
    }

    private mutating func appendRecord(_ rule: FilterRule, listIndex: UInt16, flags: UInt8) {
        guard records.count <= Self.maximumRuleCount else { return }
        let bytes = Array(rule.pattern.utf8)
        let hash = hasher.hashSuffix(findIndexedSuffix(of: bytes))
        let offset = UInt32(patterns.count)
        patterns.append(contentsOf: bytes)
        records.append(
            Record(hash: hash, offset: offset, listIndex: listIndex, length: UInt8(bytes.count), flags: flags))
    }

    private func findIndexedSuffix(of pattern: [UInt8]) -> ArraySlice<UInt8> {
        guard let lastStar = pattern.lastIndex(of: Self.star) else { return pattern[...] }
        let remainder = pattern[(lastStar + 1)...]
        guard let firstDot = remainder.firstIndex(of: Self.dot) else { return [] }
        return remainder[(firstDot + 1)...]
    }

    private func computeBucketCount() -> Int {
        var count = 1
        while count < records.count { count *= 2 }
        return count
    }

    private func sortRecordsByBucket(bucketCount: Int) -> (records: [Record], offsets: [Int]) {
        let mask = UInt64(bucketCount - 1)
        let offsets = computeBucketOffsets(bucketCount: bucketCount, mask: mask)
        var cursors = offsets
        var sorted = records
        for record in records {
            let bucket = Int(record.hash & mask)
            sorted[cursors[bucket]] = record
            cursors[bucket] += 1
        }
        return (sorted, offsets)
    }

    private func computeBucketOffsets(bucketCount: Int, mask: UInt64) -> [Int] {
        var offsets = [Int](repeating: 0, count: bucketCount + 1)
        for record in records { offsets[Int(record.hash & mask) + 1] += 1 }
        for index in 1...bucketCount { offsets[index] += offsets[index - 1] }
        return offsets
    }

    private func writeBucket(_ bucket: ArraySlice<Record>, to writer: inout DatabaseWriter) {
        writer.beginBucket()
        for record in selectRecords(from: bucket) { writer.writeEntry(record, pattern: readPattern(of: record)) }
    }

    private func selectRecords(from bucket: ArraySlice<Record>) -> [Record] {
        if bucket.count > Self.pairwiseLimit { return selectRecordsByKey(from: bucket) }
        return bucket.indices.filter { shouldKeep($0, in: bucket) }.map { bucket[$0] }
    }

    private func selectRecordsByKey(from bucket: ArraySlice<Record>) -> [Record] {
        var seen = Set(bucket.filter { $0.flags & Self.excludedBit != 0 }.map(makeKey))
        return bucket.filter { $0.flags & Self.excludedBit == 0 && seen.insert(makeKey(for: $0)).inserted }
    }

    private func makeKey(for record: Record) -> RecordKey {
        RecordKey(flags: record.flags & ~Self.excludedBit, pattern: readPattern(of: record))
    }

    private func shouldKeep(_ index: Int, in bucket: ArraySlice<Record>) -> Bool {
        let record = bucket[index]
        guard record.flags & Self.excludedBit == 0 else { return false }
        let hasEarlierCopy = bucket[..<index].contains { $0.flags == record.flags && isSamePattern($0, record) }
        let excludedFlags = record.flags | Self.excludedBit
        return !hasEarlierCopy && !bucket.contains { $0.flags == excludedFlags && isSamePattern($0, record) }
    }

    private func isSamePattern(_ lhs: Record, _ rhs: Record) -> Bool {
        lhs.hash == rhs.hash && readPattern(of: lhs).elementsEqual(readPattern(of: rhs))
    }

    private func readPattern(of record: Record) -> ArraySlice<UInt8> {
        patterns[Int(record.offset)..<Int(record.offset) + Int(record.length)]
    }
}

struct RecordKey: Hashable {
    let flags: UInt8
    let pattern: ArraySlice<UInt8>
}

struct Record: Sendable {
    let hash: UInt64
    let offset: UInt32
    let listIndex: UInt16
    let length: UInt8
    let flags: UInt8

    var fingerprint: UInt32 { UInt32(truncatingIfNeeded: hash >> 32) }
}
