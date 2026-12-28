import FilteringCore
import Foundation
import SharedModels
import Synchronization

public struct FilterPolicy: Sendable {
    public var engine: FilterEngine
    public var pause: PauseWindow?
    public var inspectsCanonicalNames: Bool
    public var signalsLocalFiltering: Bool
    public var allowsPrivateRelay: Bool
    public var requiredHostnames: Set<String>

    public init(
        engine: FilterEngine = FilterEngine(userRules: nil, essentialRules: nil, listRules: nil),
        pause: PauseWindow? = nil, inspectsCanonicalNames: Bool = true,
        signalsLocalFiltering: Bool = true, allowsPrivateRelay: Bool = false,
        requiredHostnames: Set<String> = []
    ) {
        self.engine = engine
        self.pause = pause
        self.inspectsCanonicalNames = inspectsCanonicalNames
        self.signalsLocalFiltering = signalsLocalFiltering
        self.allowsPrivateRelay = allowsPrivateRelay
        self.requiredHostnames = requiredHostnames
    }
}

public final class FilterPolicyStore: Sendable {
    private let policy: Mutex<FilterPolicy>

    public init(_ policy: FilterPolicy = FilterPolicy()) {
        self.policy = Mutex(policy)
    }

    public var current: FilterPolicy { policy.withLock { $0 } }

    public func update(_ change: (inout sending FilterPolicy) -> Void) {
        policy.withLock { change(&$0) }
    }
}
