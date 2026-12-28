import FilterListManager
import Foundation
import Observation

@MainActor @Observable
final class BlockingCheckModel {
    private(set) var result: BlockingCheck.Result?
    private(set) var isRunning = false

    @ObservationIgnored private let check: BlockingCheck
    @ObservationIgnored private let confirmation: TunnelBlockingConfirmation
    @ObservationIgnored private var currentRun = UUID()

    init(check: BlockingCheck, tunnel: any TunnelManaging) {
        self.check = check
        confirmation = TunnelBlockingConfirmation(tunnel: tunnel)
    }

    func run() async {
        clear()
        let run = currentRun
        isRunning = true
        let result = await check.run(confirmingWith: confirmation)
        guard run == currentRun else { return }
        self.result = result
        isRunning = false
    }

    func clear() {
        currentRun = UUID()
        result = nil
        isRunning = false
    }
}

struct TunnelBlockingConfirmation: BlockingConfirming {
    let tunnel: any TunnelManaging

    func confirmBlocked(_ hostname: String) async -> Bool {
        await tunnel.send(.confirmBlockingProbe(hostname: hostname))
    }
}
