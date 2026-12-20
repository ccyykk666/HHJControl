import SwiftUI
import UIKit

@MainActor
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene,
              let appDelegate = UIApplication.shared.delegate as? AppDelegate else { return }
        let root = RootView()
            .environmentObject(appDelegate.model)
            .environmentObject(appDelegate.model.bluetooth)
            .environmentObject(appDelegate.model.store)
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        self.window = window
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        endBackgroundTask()
        guard let model = (UIApplication.shared.delegate as? AppDelegate)?.model else { return }
        model.bluetooth.setForeground(true)
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        guard let model = (UIApplication.shared.delegate as? AppDelegate)?.model else { return }
        endBackgroundTask()
        let bluetooth = model.bluetooth
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "HHJLocationHandoff") { [weak self, weak bluetooth] in
            Task { @MainActor in
                bluetooth?.completeBackgroundHandoffNow()
                self?.endBackgroundTask()
            }
        }
        bluetooth.setForeground(false) { [weak self] in
            self?.endBackgroundTask()
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }
}
