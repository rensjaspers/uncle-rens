import Foundation
import NetworkExtension
import SharedModels

final class PacketTunnelProvider: NEPacketTunnelProvider, @unchecked Sendable {
    private var controller: TunnelController?
    private var signalTasks: [Task<Void, Never>] = []

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        guard let container = AppIdentity().openContainer() else {
            return completionHandler(NEVPNError(.configurationInvalid))
        }
        let controller = TunnelController(interface: TunnelInterface(provider: self), container: container)
        self.controller = controller
        observeSignals(with: controller)
        run(controller, completionHandler: completionHandler)
    }

    private func run(_ controller: TunnelController, completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        Task {
            do {
                try await controller.start()
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping @Sendable () -> Void) {
        signalTasks.forEach { $0.cancel() }
        let controller = controller
        Task {
            await controller?.stop()
            completionHandler()
        }
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: (@Sendable (Data?) -> Void)?) {
        guard let command = try? JSONDecoder().decode(TunnelCommand.self, from: messageData) else {
            completionHandler?(nil)
            return
        }
        let controller = controller
        Task {
            let isHandled = (try? await controller?.handle(command)) != nil
            if isHandled { completionHandler?(messageData) } else { completionHandler?(nil) }
        }
    }

    override func sleep(completionHandler: @escaping @Sendable () -> Void) {
        let controller = controller
        Task {
            await controller?.prepareForSleep()
            completionHandler()
        }
    }

    override func wake() {
        let controller = controller
        Task { await controller?.recoverAfterWake() }
    }

    private func observeSignals(with controller: TunnelController) {
        let pauses = SharedSignal(.pause).observeChanges()
        let configurations = SharedSignal(.configuration).observeChanges()
        signalTasks = [
            Task { for await _ in pauses { await controller.applyPause() } },
            Task { for await _ in configurations { await controller.reloadAll() } }
        ]
    }
}
