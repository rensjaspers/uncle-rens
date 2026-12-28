import Foundation
import SharedModels
import Storage
import Testing

@testable import Stillhedge

struct ProtectionSnapshotTests {
    private let container = SharedContainer(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))

    init() throws { try container.prepare() }

    @Test(arguments: [
        (TunnelStatus.Condition.stopped, ProtectionSnapshot.State.inactive), (.filtering, .active),
        (.waitingForNetwork, .notBlocking), (.resolverUnreachable, .notBlocking)
    ])
    func readsState(of condition: TunnelStatus.Condition, expected: ProtectionSnapshot.State) throws {
        try SettingsStore(container: container).saveStatus(TunnelStatus(condition: condition, updatedAt: .now))
        #expect(ProtectionSnapshotReader(container: container).read(at: .now).state == expected)
    }
}
