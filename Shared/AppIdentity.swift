import Foundation
import Storage

struct AppIdentity: Sendable {
    let bundleIdentifier: String
    let appGroupIdentifier: String

    init(bundle: Bundle = .main) {
        bundleIdentifier = bundle.object(forInfoDictionaryKey: "AppBundleIdentifier") as? String ?? ""
        appGroupIdentifier = bundle.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String ?? ""
    }

    var tunnelBundleIdentifier: String { bundleIdentifier + ".tunnel" }
    var refreshTaskIdentifier: String { bundleIdentifier + ".refresh" }
    var maintenanceTaskIdentifier: String { bundleIdentifier + ".maintenance" }

    func openContainer() -> SharedContainer? {
        guard let container = SharedContainer(appGroupID: appGroupIdentifier) else { return nil }
        do {
            try container.prepare()
            return container
        } catch {
            return nil
        }
    }
}
