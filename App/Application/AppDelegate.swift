import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    let environment = AppEnvironment.make()

    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        environment?.backgroundUpdates.register()
        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        environment?.backgroundUpdates.schedule()
    }
}
