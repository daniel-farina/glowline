import SwiftUI
import UIKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        Task { @MainActor in
            await AppModel.shared.sync()
            completionHandler(.newData)
        }
    }
}

@main
struct GlowlineApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    init() {
        AppModel.shared.begin()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if model.onboarded {
                    DashboardView()
                } else {
                    OnboardingView()
                }
            }
            .environment(model)
        }
        .onChange(of: phase) { _, now in
            if now == .active && model.onboarded {
                Task { await model.sync() }
            }
        }
    }
}
