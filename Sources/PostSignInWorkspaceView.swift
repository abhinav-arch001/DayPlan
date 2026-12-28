import SwiftUI

enum WorkspaceStep {
    case askAI
    case modifyBoard
}

struct PostSignInWorkspaceView: View {
    @ObservedObject var store: PlanStore
    var onPinToDesktop: () -> Void
    var onOpenAISettings: () -> Void

    @State private var step: WorkspaceStep = .askAI
    @State private var goalPrompt: String = ""
    @State private var daysCount: Int = 30
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String?

    @State private var newTaskText: String = ""
    @State private var appliedBanner: Bool = false

    private let agent = AIAgentService()
    private let champagne = Color(red: 0.85, green: 0.73, blue: 0.48)
    private let ivory = Color(red: 0.96, green: 0.95, blue: 0.92)

    private let sampleGoals = [
        "Cover Python in 30 days",
        "Launch my portfolio site in 14 days",
        "Build a daily workout habit in 21 days"
    ]

    var body: some View {
        VStack(spacing: 0) {
            stepSwitcherBar
                .padding(.horizontal, 36)
                .padding(.top, 14)
                .padding(.bottom, 10)

            if step == .askAI {
                askAIStepView
            } else {
                modificationBoardView
            }
        }
    }

    private var stepSwitcherBar: some View {
        HStack(spacing: 12) {
            stepPill(title: "1. Ask AI for Plan", active: step == .askAI) {
                step = .askAI
            }

            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.35))

            stepPill(title: "2. List Modification Board", active: step == .modifyBoard) {
                ensureRoadmapExists()
                step = .modifyBoard
            }

            Spacer()

            Button {
                onOpenAISettings()
            } label: {
                Label("AI Provider", systemImage: "cpu")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.06))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private func stepPill(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: active ? .semibold : .medium, design: .rounded))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(active ? champagne.opacity(0.18) : Color.white.opacity(0.04))
                .foregroundStyle(active ? champagne : .white.opacity(0.55))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(active ? champagne.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Step 1: AI Ask Bar
    private var askAIStepView: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 10)

            VStack(spacing: 8) {
                Text("WHAT DO YOU WANT TO ACHIEVE?")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(2.0)
                    .foregroundStyle(champagne)

                Text("Ask AI for Your Task Plan")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(ivory)

                Text("Describe your goal and timeframe. Next, customize your tasks and desktop board theme.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
            }

            // AI Ask Bar Card
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(champagne)

                    TextField("e.g. Cover Python in 30 days...", text: $goalPrompt)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15))
                        .foregroundStyle(ivory)
                        .onSubmit { generateAndGoNext() }

                    Button {
                        generateAndGoNext()
                    } label: {
                        HStack(spacing: 6) {
                            if isGenerating {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(.black)
                                Text("Planning...")
                            } else {
                                Text("Next")
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 11.5, weight: .bold))
                            }
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(champagne)
                        .foregroundStyle(Color.black.opacity(0.9))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(isGenerating || goalPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(champagne.opacity(0.28), lineWidth: 1)
                )

                HStack(spacing: 12) {
                    Stepper(value: $daysCount, in: 1...90) {
                        Text("Timeframe: \(daysCount) days")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                    }

                    Spacer()

                    ForEach([7, 14, 30], id: \.self) { preset in
                        Button("\(preset)d") {
                            daysCount = preset
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(daysCount == preset ? champagne.opacity(0.22) : Color.white.opacity(0.06))
                        .foregroundStyle(daysCount == preset ? champagne : .white.opacity(0.7))
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: 640)

            // Quick Sample Prompts
            HStack(spacing: 8) {
                ForEach(sampleGoals, id: \.self) { sample in
                    Button(sample) {
                        goalPrompt = sample
                    }
                    .font(.system(size: 11))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.04))
                    .foregroundStyle(.white.opacity(0.65))
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    .buttonStyle(.plain)
                }
            }

            if let errorMessage {
                VStack(spacing: 8) {
                    Text(errorMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.red.opacity(0.9))
                        .multilineTextAlignment(.center)

                    Button("Use Default AI Tasks & Continue to Board →") {
                        let clean = goalPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
                        let sample = agent.generateOfflineSamplePlan(
                            goal: clean.isEmpty ? "Cover Python in \(daysCount) days" : clean,
                            days: daysCount
                        )
                        store.setRoadmap(sample)
                        self.errorMessage = nil
                        step = .modifyBoard
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(champagne.opacity(0.2))
                    .foregroundStyle(champagne)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(Color.red.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .frame(maxWidth: 560)
            }

            Spacer()
        }
        .padding(.horizontal, 36)
    }

    // MARK: - Step 2: List Modification Board
    private var modificationBoardView: some View {
        HStack(spacing: 18) {
            // Left: Tasks & Day Editor
            VStack(alignment: .leading, spacing: 12) {
                if let roadmap = store.roadmap, let day = store.activeDay {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(roadmap.goal)
                                .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(ivory)
                                .lineLimit(1)
                            Text("Day \(day.day) of \(max(roadmap.totalDays, roadmap.days.count)) • \(day.theme)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(champagne)
                        }

                        Spacer()

                        HStack(spacing: 6) {
                            Button { store.stepDay(-1) } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 11, weight: .bold))
                                    .frame(width: 24, height: 24)
                                    .background(Color.white.opacity(0.07))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .disabled(store.viewingDay <= 1)

                            Button { store.stepDay(1) } label: {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .bold))
                                    .frame(width: 24, height: 24)
                                    .background(Color.white.opacity(0.07))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .disabled(store.viewingDay >= max(roadmap.totalDays, roadmap.days.count))
                        }
                    }

                    // Add task bar
                    HStack(spacing: 8) {
                        TextField("Add a custom task to Day \(day.day)...", text: $newTaskText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12.5))
                            .foregroundStyle(ivory)
                            .onSubmit { addCustomTask() }

                        Button {
                            addCustomTask()
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(champagne)
                        }
                        .buttonStyle(.plain)
                        .disabled(newTaskText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

                    // Editable tasks list
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(day.tasks) { task in
                                EditableBoardTaskRow(
                                    task: task,
                                    accent: champagne,
                                    onToggle: { store.toggleTask(task) },
                                    onRename: { title in store.updateTaskTitle(task, title: title) },
                                    onDelete: { store.deleteTask(task) }
                                )
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.035))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )

            // Right: Board Theme & Desktop Pinning Controls
            VStack(alignment: .leading, spacing: 14) {
                Text("BOARD THEME")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(champagne)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(BoardTheme.allCases) { theme in
                        Button {
                            store.boardTheme = theme
                        } label: {
                            VStack(spacing: 5) {
                                Circle()
                                    .fill(theme.swatchColor)
                                    .frame(width: 24, height: 24)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(
                                                store.boardTheme == theme ? champagne : Color.white.opacity(0.25),
                                                lineWidth: store.boardTheme == theme ? 2 : 1
                                            )
                                    )
                                Text(theme.displayName)
                                    .font(.system(size: 10.5, weight: store.boardTheme == theme ? .semibold : .regular))
                                    .foregroundStyle(store.boardTheme == theme ? ivory : .white.opacity(0.65))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background(store.boardTheme == theme ? Color.white.opacity(0.09) : Color.white.opacity(0.03))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Background Intensity")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.7))
                        Spacer()
                        Text("\(Int(store.boardOpacity * 100))%")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(champagne)
                    }
                    Slider(value: $store.boardOpacity, in: 0.25...1.0)
                        .tint(champagne)
                }

                Divider().background(Color.white.opacity(0.08))

                Text("DESKTOP PINNING")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(champagne)

                Picker("Mode", selection: $store.widgetMode) {
                    Text("Desktop").tag(WidgetMode.desktopPinned)
                    Text("Floating").tag(WidgetMode.floating)
                }
                .pickerStyle(.segmented)

                Toggle("Lock desktop position", isOn: $store.isPositionLocked)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.8))

                Spacer()

                if appliedBanner {
                    Text("Pinned & updated on your desktop!")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.green)
                }

                Button {
                    onPinToDesktop()
                    appliedBanner = true
                } label: {
                    HStack {
                        Spacer()
                        Image(systemName: "pin.fill")
                            .font(.system(size: 11.5))
                        Text("Pin & Apply to Desktop")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                    }
                    .padding(.vertical, 10)
                    .background(champagne)
                    .foregroundStyle(Color.black.opacity(0.9))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .frame(width: 280)
            .background(Color.white.opacity(0.035))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .padding(.horizontal, 36)
        .padding(.bottom, 24)
    }

    private func generateAndGoNext() {
        let clean = goalPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }

        errorMessage = nil
        isGenerating = true
        let config = store.aiConfig

        Task {
            do {
                let roadmap = try await agent.generateRoadmap(goal: clean, days: daysCount, config: config)
                await MainActor.run {
                    store.setRoadmap(roadmap)
                    isGenerating = false
                    step = .modifyBoard
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isGenerating = false
                }
            }
        }
    }

    private func ensureRoadmapExists() {
        if store.roadmap == nil {
            let clean = goalPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
            let sample = agent.generateOfflineSamplePlan(
                goal: clean.isEmpty ? "My Daily Focus Plan" : clean,
                days: daysCount
            )
            store.setRoadmap(sample)
        }
    }

    private func addCustomTask() {
        let trimmed = newTaskText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.addTaskToActiveDay(trimmed)
        newTaskText = ""
    }
}

private struct EditableBoardTaskRow: View {
    let task: PlanTask
    let accent: Color
    let onToggle: () -> Void
    let onRename: (String) -> Void
    let onDelete: () -> Void

    @State private var isEditing = false
    @State private var draft = ""

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(task.completed ? accent : .white.opacity(0.5))
            }
            .buttonStyle(.plain)

            if isEditing {
                TextField("Task title", text: $draft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .onSubmit {
                        onRename(draft)
                        isEditing = false
                    }
            } else {
                Text(task.title)
                    .font(.system(size: 12.5))
                    .strikethrough(task.completed)
                    .foregroundStyle(task.completed ? .white.opacity(0.45) : .white.opacity(0.92))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onTapGesture(count: 2) {
                        draft = task.title
                        isEditing = true
                    }
            }

            Button {
                if isEditing {
                    onRename(draft)
                    isEditing = false
                } else {
                    draft = task.title
                    isEditing = true
                }
            } label: {
                Image(systemName: isEditing ? "checkmark" : "pencil")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))
            }
            .buttonStyle(.plain)

            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}
