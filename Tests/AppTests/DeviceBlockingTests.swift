import Foundation
import Testing

@testable import Stillhedge

@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["STILLHEDGE_DEVICE_TESTS"] == "1"))
struct DeviceBlockingTests {
    @Test func blocksThroughActiveTunnel() async throws {
        let environment = try #require(AppEnvironment.make())
        await environment.protection.refresh()
        await environment.blockingCheck.run()
        #expect(environment.blockingCheck.result == .working)
    }
}
