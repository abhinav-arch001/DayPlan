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
    @State private var messages: [ChatMessage] = []
    @State private var composerText: String = ""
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

    // MARK: - Step 1: Multi-Turn AI Chat
    private var askAIStepView: some View {
        VStack(spacing: 0) {
            if messages.isEmpty {
                emptyChatWelcomeView
            } else {
                chatThreadView
            }

            if let errorMessage {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red.opacity(0.9))
                        .font(.system(size: 12))

                    Text(errorMessage)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.red.opacity(0.9))
                        .lineLimit(2)

                    Spacer()

                    Button("Use Offline Sample") {
                        let lastGoal = messages.last(where: { $0.role == .user })?.text ?? "Cover Python in \(daysCount) days"
                        let sample = agent.generateOfflineSamplePlan(goal: lastGoal, days: daysCount)
                        store.setRoadmap(sample)
                        messages.append(
                            ChatMessage(
                                role: .assistant,
                                text: "I created an offline sample roadmap for you. Click below to customize and pin it.",
                                roadmap: sample
                            )
                        )
                        self.errorMessage = nil
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(champagne.opacity(0.2))
                    .foregroundStyle(champagne)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color.red.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 36)
                .padding(.bottom, 8)
            }

            pinnedComposerBar
                .padding(.horizontal, 36)
                .padding(.bottom, 20)
                .padding(.top, 6)
        }
    }

    private var emptyChatWelcomeView: some View {
        VStack(spacing: 18) {
            Spacer()

            VStack(spacing: 8) {
                Text("AI GOAL PLANNER")
                    .font(.system(size: 10.5, weight: .semibold))
                    .tracking(2.0)
                    .foregroundStyle(champagne)

                Text("What do you want to achieve?")
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .foregroundStyle(ivory)

                Text("Chat naturally about your goal, or pick a starter prompt below to generate a day-by-day checklist.")
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }

            HStack(spacing: 8) {
                ForEach(sampleGoals, id: \.self) { sample in
                    Button(sample) {
                        sendMessage(sample)
                    }
                    .font(.system(size: 11.5, weight: .medium))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.05))
                    .foregroundStyle(.white.opacity(0.8))
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(champagne.opacity(0.24), lineWidth: 1))
                    .buttonStyle(.plain)
                }
            }

            Spacer()
        }
        .padding(.horizontal, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var chatThreadView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 14) {
                    ForEach(messages) { msg in
                        chatBubbleRow(for: msg)
                            .id(msg.id)
                    }

                    if isGenerating {
                        thinkingBubble
                            .id("thinking-indicator")
                    }
                }
                .padding(.horizontal, 36)
                .padding(.vertical, 12)
            }
            .onChange(of: messages.count) { _, _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: isGenerating) { _, _ in
                scrollToBottom(proxy: proxy)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) {
            if isGenerating {
                proxy.scrollTo("thinking-indicator", anchor: .bottom)
            } else if let lastId = messages.last?.id {
                proxy.scrollTo(lastId, anchor: .bottom)
            }
        }
    }

    @ViewBuilder
    private func chatBubbleRow(for msg: ChatMessage) -> some View {
        if msg.role == .user {
            HStack {
                Spacer(minLength: 90)
                Text(msg.text)
                    .font(.system(size: 13))
                    .foregroundStyle(ivory)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(champagne.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(champagne.opacity(0.32), lineWidth: 1)
                    )
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(champagne)
                    .frame(width: 26, height: 26)
                    .background(champagne.opacity(0.12))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 10) {
                    Text(msg.text)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)

                    if let roadmap = msg.roadmap {
                        inlinePlanPreviewCard(roadmap: roadmap)
                    }
                }

                Spacer(minLength: 60)
            }
        }
    }

    private var thinkingBubble: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(champagne)
                .frame(width: 26, height: 26)
                .background(champagne.opacity(0.12))
                .clipShape(Circle())

            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                    .tint(champagne)
                Text("Thinking...")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Spacer()
        }
    }

    private func inlinePlanPreviewCard(roadmap: GoalRoadmap) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(roadmap.goal)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(ivory)
                    .lineLimit(1)

                Spacer()

                Text("\(max(roadmap.totalDays, roadmap.days.count)) days")
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(champagne.opacity(0.2))
                    .foregroundStyle(champagne)
                    .clipShape(Capsule())
            }

            if let day1 = roadmap.days.first {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Day 1 • \(day1.theme)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(champagne.opacity(0.95))

                    ForEach(day1.tasks.prefix(3)) { task in
                        HStack(spacing: 6) {
                            Image(systemName: "circle")
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.45))
                            Text(task.title)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                    }
                }
            }

            HStack {
                Text(roadmap.sourceLabel ?? "Offline Default")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.5))

                Spacer()

                Button {
                    store.setRoadmap(roadmap)
                    step = .modifyBoard
                } label: {
                    HStack(spacing: 6) {
                        Text("Customize & Pin to Desktop")
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(champagne)
                    .foregroundStyle(Color.black.opacity(0.9))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.045))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(champagne.opacity(0.28), lineWidth: 1)
        )
    }

    private var pinnedComposerBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text("Timeframe:")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.55))

                ForEach([7, 14, 30], id: \.self) { preset in
                    Button("\(preset)d") {
                        daysCount = preset
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(daysCount == preset ? champagne.opacity(0.22) : Color.white.opacity(0.06))
                    .foregroundStyle(daysCount == preset ? champagne : .white.opacity(0.65))
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                }

                Stepper(value: $daysCount, in: 1...90) {
                    Text("\(daysCount) days")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                }
                .controlSize(.small)

                Spacer()
            }

            HStack(alignment: .bottom, spacing: 10) {
                TextField("Ask DayPlan AI (e.g., Cover Python in 30 days)...", text: $composerText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13.5))
                    .foregroundStyle(ivory)
                    .lineLimit(1...5)
                    .onSubmit {
                        sendMessage(composerText)
                    }

                Button {
                    sendMessage(composerText)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(
                            composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isGenerating
                            ? champagne.opacity(0.35)
                            : champagne
                        )
                        .foregroundStyle(Color.black.opacity(0.9))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(isGenerating || composerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(champagne.opacity(0.24), lineWidth: 1)
        )
    }

    // MARK: - Step 2: List Modification Board
    private var modificationBoardView: some View {
        HStack(spacing: 18) {
            // Left: Tasks & Day Editor
            VStack(alignment: .leading, spacing: 12) {
                if let roadmap = store.roadmap, let day = store.activeDay {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(roadmap.goal)
                                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(ivory)
                                    .lineLimit(1)

                                Text(roadmap.sourceLabel ?? "Offline Default")
                                    .font(.system(size: 10, weight: .medium))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        (roadmap.sourceLabel?.contains("Gemini") == true)
                                        ? champagne.opacity(0.18)
                                        : Color.white.opacity(0.08)
                                    )
                                    .foregroundStyle(
                                        (roadmap.sourceLabel?.contains("Gemini") == true)
                                        ? champagne
                                        : .white.opacity(0.65)
                                    )
                                    .clipShape(Capsule())
                            }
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

    private func sendMessage(_ rawText: String) {
        let clean = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !isGenerating else { return }

        errorMessage = nil
        composerText = ""
        let userMsg = ChatMessage(role: .user, text: clean)
        messages.append(userMsg)
        isGenerating = true

        let historySnapshot = messages
        let config = store.aiConfig
        let requestedDays = daysCount

        Task {
            do {
                if config.providerType == .gemini {
                    let response = try await AIService.shared.askOrGenerate(
                        messages: historySnapshot,
                        requestedDays: requestedDays
                    )
                    await MainActor.run {
                        isGenerating = false
                        switch response {
                        case .chat(let message):
                            messages.append(ChatMessage(role: .assistant, text: message))
                        case .plan(let roadmap, _):
                            store.setRoadmap(roadmap)
                            let summary = "Here is your \(max(roadmap.totalDays, roadmap.days.count))-day roadmap for \"\(roadmap.goal)\". Review it below or click Customize & Pin to Desktop."
                            messages.append(ChatMessage(role: .assistant, text: summary, roadmap: roadmap))
                        }
                    }
                } else {
                    let roadmap = try await agent.generateRoadmap(goal: clean, days: requestedDays, config: config)
                    await MainActor.run {
                        isGenerating = false
                        store.setRoadmap(roadmap)
                        let summary = "Here is your \(max(roadmap.totalDays, roadmap.days.count))-day roadmap for \"\(roadmap.goal)\"."
                        messages.append(ChatMessage(role: .assistant, text: summary, roadmap: roadmap))
                    }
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
            let lastUser = messages.last(where: { $0.role == .user })?.text ?? ""
            let sample = agent.generateOfflineSamplePlan(
                goal: lastUser.isEmpty ? "My Daily Focus Plan" : lastUser,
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
