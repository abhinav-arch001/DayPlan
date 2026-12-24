import SwiftUI

struct GoalCreatorSheet: View {
    @ObservedObject var store: PlanStore
    var onOpenSettings: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var goalText: String = ""
    @State private var totalDays: Int = 30
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String?

    private let agent = AIAgentService()
    private let presetDays = [7, 14, 30]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("New AI Goal Roadmap", systemImage: "sparkles")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Spacer()
                Button("Cancel") { dismiss() }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("What do you want to achieve?")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                TextField("e.g., Cover Python in 30 days", text: $goalText)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Timeframe (days)")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Stepper(value: $totalDays, in: 1...90) {
                        Text("\(totalDays) days")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                    }

                    Spacer()

                    ForEach(presetDays, id: \.self) { preset in
                        Button("\(preset)d") {
                            totalDays = preset
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "cpu")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text("Provider: \(store.providerType.displayName)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Settings") {
                    dismiss()
                    onOpenSettings()
                }
                .font(.system(size: 11, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
            }

            if let errorMessage {
                VStack(alignment: .leading, spacing: 8) {
                    Text(errorMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)

                    Button("Generate Offline Sample Plan Instead") {
                        let cleanGoal = goalText.trimmingCharacters(in: .whitespacesAndNewlines)
                        let sample = agent.generateOfflineSamplePlan(
                            goal: cleanGoal.isEmpty ? "Cover Python in \(totalDays) days" : cleanGoal,
                            days: totalDays
                        )
                        store.setRoadmap(sample)
                        dismiss()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(10)
                .background(Color.red.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            Spacer(minLength: 4)

            HStack {
                Spacer()
                Button {
                    generatePlan()
                } label: {
                    if isGenerating {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Generating Roadmap...")
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                    } else {
                        Text("Generate Roadmap")
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isGenerating || goalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 360, height: errorMessage == nil ? 280 : 350)
    }

    private func generatePlan() {
        let cleanGoal = goalText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanGoal.isEmpty else { return }

        errorMessage = nil
        isGenerating = true

        let config = store.aiConfig
        Task {
            do {
                let roadmap = try await agent.generateRoadmap(goal: cleanGoal, days: totalDays, config: config)
                await MainActor.run {
                    store.setRoadmap(roadmap)
                    isGenerating = false
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isGenerating = false
                }
            }
        }
    }
}
