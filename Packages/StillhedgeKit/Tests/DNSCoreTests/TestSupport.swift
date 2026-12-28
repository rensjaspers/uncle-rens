import FilteringCore
import Foundation
import SharedModels
import Synchronization

@testable import DNSCore

func encodeName(_ name: String) -> [UInt8] {
    name.split(separator: ".").flatMap { [UInt8($0.utf8.count)] + Array($0.utf8) } + [0]
}

func makeQuery(_ name: String, type: UInt16 = 1, id: UInt16 = 0x1234, responseSize: UInt16? = nil) -> [UInt8] {
    var message: [UInt8] = []
    message.appendBigEndian(id)
    message += [1, 0, 0, 1, 0, 0, 0, 0, 0, 0]
    message += encodeName(name)
    message.appendBigEndian(type)
    message += [0, 1]
    if let responseSize { appendOptions(responseSize: responseSize, to: &message) }
    return message
}

func appendOptions(responseSize: UInt16, to message: inout [UInt8]) {
    message.writeBigEndian(1, at: 10)
    message += [0, 0, 41]
    message.appendBigEndian(responseSize)
    message += [0, 0, 0, 0, 0, 0]
}

func makeStream(_ query: [UInt8]) -> [UInt8] { [0, UInt8(query.count)] + query }

func makeAnswer(to query: DNSQuery, aliases: [String] = [], padding: Int = 0) -> [UInt8] {
    var response = makeAnswerHeader(to: query, recordCount: aliases.count + 1)
    var owner = query.hostname
    for alias in aliases {
        appendRecord(owner: encodeName(owner), type: 5, data: encodeName(alias), to: &response)
        owner = alias
    }
    appendRecord(owner: encodeName(owner), type: 16, data: [UInt8](repeating: 7, count: max(4, padding)), to: &response)
    return response
}

func makeAnswerHeader(to query: DNSQuery, recordCount: Int) -> [UInt8] {
    var response = Array(query.message[..<query.questionEnd])
    response[2] = 0x81
    response[3] = 0x80
    response.writeBigEndian(UInt16(recordCount), at: 6)
    response.writeBigEndian(0, at: 10)
    return response
}

func appendRecord(owner: [UInt8], type: UInt16, data: [UInt8], to response: inout [UInt8]) {
    response += owner
    response.appendBigEndian(type)
    response += [0, 1, 0, 0, 0, 60]
    response.appendBigEndian(UInt16(data.count))
    response += data
}

func makeEngine(_ rules: [FilterRule]) throws -> FilterEngine {
    var builder = FilterDatabaseBuilder()
    let index = builder.addList(id: "list")
    rules.forEach { builder.append($0, listIndex: index) }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).swdb")
    try builder.build().write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    return FilterEngine(userRules: nil, essentialRules: nil, listRules: try FilterDatabase(contentsOf: url))
}

func makeBlockRule(_ pattern: String) -> FilterRule {
    FilterRule(pattern: pattern, scope: .subtree, action: .block)
}

final class StubResolver: DNSResolving {
    private let names = Mutex<[String]>([])
    private let makeReply: @Sendable (DNSQuery) async throws -> [UInt8]

    init(makeReply: @escaping @Sendable (DNSQuery) async throws -> [UInt8] = { makeAnswer(to: $0) }) {
        self.makeReply = makeReply
    }

    var resolvedNames: [String] { names.withLock { $0 } }

    func resolve(_ query: DNSQuery) async throws -> [UInt8] {
        names.withLock { $0.append(query.hostname) }
        return try await makeReply(query)
    }
}

final class StubTransport: DNSTransport {
    private let calls = Mutex(0)
    private let makeReply: @Sendable ([UInt8], Int) async throws -> [UInt8]

    init(makeReply: @escaping @Sendable ([UInt8], Int) async throws -> [UInt8]) {
        self.makeReply = makeReply
    }

    var callCount: Int { calls.withLock { $0 } }

    func exchange(_ query: [UInt8]) async throws -> [UInt8] {
        let call = calls.withLock { count in
            count += 1
            return count
        }
        return try await makeReply(query, call)
    }
}

actor EventRecorder: QueryRecording {
    private(set) var events: [ActivityEvent] = []

    func record(_ event: ActivityEvent) {
        events.append(event)
    }
}
