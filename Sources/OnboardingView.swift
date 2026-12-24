import SwiftUI

struct OnboardingView: View {
    var onEnableAndPin: (Bool) -> Void
    @State private var launchAtLogin = true

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "checklist.checked")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 48, height: 48)
                    .background(Color.accentColor.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Welcome to DayPlan")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                    Text("AI-powered goal-to-task desktop checklist")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                featureRow(
                    icon: "macwindow.on.rectangle",
                    title: "Desktop Overlay Access",
                    detail: "DayPlan pins a translucent checklist directly to your desktop wallpaper behind normal app windows. You can drag it anywhere or lock its position from the menu bar."
                )

                featureRow(
                    icon: "sparkles",
                    title: "Local & Open-Source AI",
                    detail: "Break any goal into a multi-day roadmap using local Ollama (default) or any OpenAI-compatible API, showing only today's tasks."
                )
            }
            .padding(14)
            .background(Color.primary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Toggle("Launch DayPlan automatically at login", isOn: $launchAtLogin)
                .font(.system(size: 13))

            Spacer()

            HStack {
                Spacer()
                Button {
                    onEnableAndPin(launchAtLogin)
                } label: {
                    Text("Enable & Pin to Desktop")
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 440, height: 340)
    }

    private func featureRow(icon: String, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 22)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
