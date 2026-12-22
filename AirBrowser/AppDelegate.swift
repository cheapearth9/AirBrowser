import UIKit

/// Classic (non-scene) lifecycle, set up the same way as MeloNX: the Info.plist declares no scene configuration,
/// and the app creates its own window here. MeloNX gets its monitor this way inside LiveContainer.
@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Main iPad screen: browser UI with the touchpad & keyboard controls.
        let mainWindow = MainWindow(frame: UIScreen.main.bounds)
        mainWindow.rootViewController = MainAppViewController()
        mainWindow.makeKeyAndVisible()
        window = mainWindow
        return true
    }
}
