import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @State private var asking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "figure.walk.circle")
                    .font(.system(size: 56, weight: .light))
                    .foregroundStyle(.tint)
                    .padding(.top, 32)
                Text("Your day, on your Mac")
                    .font(.largeTitle.weight(.semibold))
                Text("Glowline shows today's activity on the strip along the top of your Mac's screen. This app is what gets the numbers there.")
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 16) {
                    point("heart.text.square", "What is read", "Today's steps, active energy, walking and running distance, stand hours and exercise minutes. More kinds, such as sleep or heart rate, are off until you turn them on. Nothing is written to Health.")
                    point("icloud", "Where it goes", "One small record with today's totals is saved to your own private iCloud storage. Your Mac reads it from there.")
                    point("lock", "Who can see it", "Only devices signed in to your Apple Account. No other server is involved.")
                    point("clock", "How fresh it is", "iOS wakes this app about once an hour when new data arrives. Open the app for an immediate update.")
                }
                if model.health == .unavailable {
                    Label("Health data is not available on this device.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                Button {
                    asking = true
                    Task {
                        await model.grant()
                        asking = false
                    }
                } label: {
                    Text(asking ? "Asking..." : "Continue")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(asking || model.health == .unavailable)
                Text("iOS will ask which kinds of data to share. You can change this later in Settings, under Health, Data Access and Devices.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
        }
    }

    private func point(_ icon: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
