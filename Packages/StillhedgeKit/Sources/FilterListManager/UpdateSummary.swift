import SharedModels

public struct UpdateSummary: Sendable, Equatable {
    public internal(set) var updatedListIDs: [String] = []
    public internal(set) var unchangedListIDs: [String] = []
    public internal(set) var failures: [String: FilterListFailure] = [:]
    public internal(set) var didActivateFilters = false

    public init() {}
}
