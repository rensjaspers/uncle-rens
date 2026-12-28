import FilteringCore
import Foundation
import SharedModels

public struct FilterCompiler: Sendable {
    public static let essentialListID = "stillhedge-essential"
    public static let userListID = "user"
    private static let essentialHostnames = ["captive.apple.com"]

    private let parser = FilterListParser()

    public init() {}

    public func compile(_ lists: [(id: String, loadText: () throws -> String)]) throws -> Data {
        var builder = FilterDatabaseBuilder()
        for list in lists {
            let index = builder.addList(id: list.id)
            _ = parser.parse(try list.loadText()) { append($0, to: &builder, listIndex: index) }
        }
        return try builder.build()
    }

    public func compileUserRules(_ rules: [String]) throws -> Data {
        var builder = FilterDatabaseBuilder()
        let index = builder.addList(id: Self.userListID)
        for rule in rules {
            append(parser.parseLine(rule[...], format: .adblock), to: &builder, listIndex: index)
        }
        return try builder.build()
    }

    public func compileEssentialRules() throws -> Data {
        var builder = FilterDatabaseBuilder()
        let index = builder.addList(id: Self.essentialListID)
        for hostname in Self.essentialHostnames {
            builder.append(FilterRule(pattern: hostname, scope: .exact, action: .allow), listIndex: index)
        }
        return try builder.build()
    }

    private func append(_ line: ParsedLine, to builder: inout FilterDatabaseBuilder, listIndex: UInt16) {
        switch line {
        case .rules(let rules): for rule in rules { builder.append(rule, listIndex: listIndex) }
        case .exclusion(let rule): builder.exclude(rule, listIndex: listIndex)
        case .ignored, .unsupported: break
        }
    }
}
