import SwiftUI

enum ActiveWidgetSheet: Identifiable {
    case newGoal
    case settings

    var id: Self { self }
}

@MainActor
final class WidgetUIState: ObservableObject {
    @Published var activeSheet: ActiveWidgetSheet?
}

struct ContentView: View {
    @ObservedObject var store: PlanStore
    @ObservedObject var uiState: WidgetUIState

    @State private var newTaskTitle: String = ""

    var body: some View {
        ZStack {
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .opacity(store.boardTheme == .transparent ? max(0.35, store.boardOpacity) : 1.0)

            if store.boardTheme != .transparent {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(store.boardTheme.tintOverlay.opacity(store.boardOpacity * 0.72))
            }

            VStack(spacing: 0) {
                headerView
                Divider().opacity(0.22)

                if let roadmap = store.roadmap, let day = store.activeDay {
                    roadmapBanner(roadmap: roadmap, day: day)
                    Divider().opacity(0.18)
                    tasksScrollView(day: day)
                    Divider().opacity(0.18)
                    quickAddBar
                } else {
                    emptyGoalState
                }
            }
            .foregroundStyle(store.boardTheme.prefersDarkText ? Color.black.opacity(0.88) : Color.primary)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        store.boardTheme.prefersDarkText
                        ? Color.black.opacity(0.12)
                        : Color.white.opacity(0.18),
                        lineWidth: 1
                    )
            )
        }
        .preferredColorScheme(store.boardTheme.prefersDarkText ? .light : .dark)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(item: $uiState.activeSheet) { sheet in
            switch sheet {
            case .newGoal:
                GoalCreatorSheet(store: store) {
                    uiState.activeSheet = .settings
                }
            case .settings:
                SettingsSheet(store: store)
            }
        }
    }

    private var headerView: some View {
        HStack(spacing: 8) {
            Image(systemName: "checklist")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)

            Text("DayPlan")
                .font(.system(size: 14, weight: .semibold, design: .rounded))

            if store.isPositionLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .help("Position locked (unlock from menu bar)")
            }

            Spacer()

            Button {
                store.toggleMode()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: store.widgetMode.iconName)
                        .font(.system(size: 10.5, weight: .medium))
                    Text(store.widgetMode.shortLabel)
                        .font(.system(size: 10.5, weight: .medium))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    store.widgetMode == .floating
                    ? Color.accentColor.opacity(0.24)
                    : Color.white.opacity(0.08)
                )
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(store.widgetMode.label)

            Button {
                uiState.activeSheet = .newGoal
            } label: {
                Image(systemName: "sparkles")
                    .font(.system(size: 11.5, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Create new AI goal roadmap")

            Button {
                uiState.activeSheet = .settings
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 11.5, weight: .medium))
                    .frame(width: 24, height: 24)
                    .background(Color.white.opacity(0.08))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .help("AI Provider Settings")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private func roadmapBanner(roadmap: GoalRoadmap, day: PlanDay) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(roadmap.goal)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            HStack(spacing: 6) {
                Button {
                    store.stepDay(-1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 10.5, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(Color.white.opacity(0.07))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(store.viewingDay <= 1)

                Text("Day \(day.day) of \(max(roadmap.totalDays, roadmap.days.count))")
                    .font(.system(size: 13, weight: .bold, design: .rounded))

                Button {
                    store.stepDay(1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10.5, weight: .bold))
                        .frame(width: 20, height: 20)
                        .background(Color.white.opacity(0.07))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(store.viewingDay >= max(roadmap.totalDays, roadmap.days.count))

                if !store.isViewingToday {
                    Button("Today") {
                        store.goToToday()
                    }
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.24))
                    .foregroundStyle(Color.accentColor)
                    .clipShape(Capsule())
                    .buttonStyle(.plain)
                }

                Spacer()

                let doneCount = day.tasks.filter(\.completed).count
                Text("\(doneCount)/\(day.tasks.count)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Text(day.theme)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.primary.opacity(0.9))
                .lineLimit(2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.04))
    }

    private func tasksScrollView(day: PlanDay) -> some View {
        ScrollView {
            LazyVStack(spacing: 4) {
                ForEach(day.tasks) { task in
                    DayTaskRow(
                        task: task,
                        onToggle: { store.toggleTask(task) },
                        onDelete: { store.deleteTask(task) }
                    )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
    }

    private var quickAddBar: some View {
        HStack(spacing: 8) {
            TextField("Add a task to Day \(store.viewingDay)...", text: $newTaskTitle)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .onSubmit { submitCustomTask() }

            Button {
                submitCustomTask()
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(
                        newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? Color.secondary.opacity(0.45)
                        : Color.accentColor
                    )
            }
            .buttonStyle(.plain)
            .disabled(newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.04))
    }

    private var emptyGoalState: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "sparkles")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(Color.accentColor)

            VStack(spacing: 4) {
                Text("Turn a Goal into Today's Checklist")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Text("Set a goal like \"Cover Python in 30 days\" and DayPlan's AI will build your daily roadmap.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }

            Button {
                uiState.activeSheet = .newGoal
            } label: {
                Label("Create AI Goal", systemImage: "plus")
                    .font(.system(size: 12.5, weight: .semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
            }
            .buttonStyle(.borderedProminent)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func submitCustomTask() {
        let trimmed = newTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.addTaskToActiveDay(trimmed)
        newTaskTitle = ""
    }
}

private struct DayTaskRow: View {
    let task: PlanTask
    let onToggle: () -> Void
    let onDelete: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Button(action: onToggle) {
                Image(systemName: task.completed ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(task.completed ? Color.accentColor : Color.secondary.opacity(0.85))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .padding(.top, 1)

            Text(task.title)
                .font(.system(size: 13))
                .strikethrough(task.completed, color: .secondary)
                .foregroundStyle(task.completed ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)

            if isHovering {
                Button(action: onDelete) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .background(Color.white.opacity(0.08))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isHovering ? Color.white.opacity(0.09) : Color.clear)
        )
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.12)) {
                isHovering = hovering
            }
        }
    }
}
