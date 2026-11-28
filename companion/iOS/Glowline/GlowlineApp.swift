import SwiftUI

@main
struct GlowlineApp: App {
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
