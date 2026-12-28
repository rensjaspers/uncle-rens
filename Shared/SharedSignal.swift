import Foundation
import notify

final class SharedSignal: Sendable {
    enum Kind: String {
        case pause
        case configuration
        case status
    }

    private let name: String

    init(_ kind: Kind, identity: AppIdentity = AppIdentity()) {
        name = identity.appGroupIdentifier + "." + kind.rawValue
    }

    func send() {
        notify_post(name)
    }

    func observeChanges() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            var token: Int32 = 0
            let status = notify_register_dispatch(name, &token, .global()) { _ in continuation.yield() }
            guard status == NOTIFY_STATUS_OK else { return continuation.finish() }
            continuation.onTermination = { [token] _ in notify_cancel(token) }
        }
    }
}
