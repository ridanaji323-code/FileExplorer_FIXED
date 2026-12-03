import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let bar = UIToolbarAppearance()
        bar.configureWithDefaultBackground()
        UIToolbar.appearance().standardAppearance = bar
        UIToolbar.appearance().scrollEdgeAppearance = bar
        UIToolbar.appearance().compactAppearance = bar

        let nav = UINavigationController(rootViewController: FileBrowserViewController(directory: URL(fileURLWithPath: "/")))
        nav.setToolbarHidden(false, animated: false)

        let w = UIWindow(frame: UIScreen.main.bounds)
        w.tintColor = Theme.accent
        w.rootViewController = nav
        w.makeKeyAndVisible()
        window = w
        return true
    }
}
