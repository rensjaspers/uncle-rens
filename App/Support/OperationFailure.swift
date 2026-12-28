import Foundation

struct OperationFailure: Identifiable, Equatable {
    let id = UUID()
    let error: any Error

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
}
