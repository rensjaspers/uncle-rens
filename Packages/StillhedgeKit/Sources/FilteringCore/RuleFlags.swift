import SharedModels

struct RuleFlags: Equatable {
    private static let scopeMask: UInt8 = 0b0000_0111
    private static let allowBit: UInt8 = 0b0000_1000
    private static let importantBit: UInt8 = 0b0001_0000

    let rawValue: UInt8

    init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    init(rule: FilterRule) {
        var value = rule.scope.rawValue
        if rule.action == .allow { value |= Self.allowBit }
        if rule.isImportant { value |= Self.importantBit }
        rawValue = value
    }

    var scope: RuleScope? { RuleScope(rawValue: rawValue & Self.scopeMask) }
    var isImportant: Bool { rawValue & Self.importantBit != 0 }

    var action: RuleAction {
        if rawValue & Self.allowBit != 0 { return .allow }
        return .block
    }

    var rank: Int {
        switch (action, isImportant) {
        case (.allow, true): 4
        case (.block, true): 3
        case (.allow, false): 2
        case (.block, false): 1
        }
    }
}
