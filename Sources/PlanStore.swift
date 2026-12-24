import Foundation
import SwiftUI

struct PlanTask: Identifiable, Codable, Equatable {
    let id: String
    var title: String
    var completed: Bool

    init(id: String = UUID().uuidString, title: String, completed: Bool = false) {
        self.id = id
        self.title = title
        self.completed = completed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawId = (try? container.decode(String.self, forKey: .id)) ?? ""
        self.id = rawId.isEmpty || rawId == "uuid" ? UUID().uuidString : rawId
        self.title = try container.decode(String.self, forKey: .title)
        self.completed = (try? container.decode(Bool.self, forKey: .completed)) ?? false
    }
}

struct PlanDay: Identifiable, Codable, Equatable {
    var id: Int { day }
    let day: Int
    var theme: String
    var tasks: [PlanTask]
}

struct GoalRoadmap: Codable, Equatable {
    var goal: String
    var totalDays: Int
    var days: [PlanDay]
    var startDate: Date

    enum CodingKeys: String, CodingKey {
        case goal
        case totalDays = "total_days"
        case days
        case startDate = "start_date"
    }

    init(goal: String, totalDays: Int, days: [PlanDay], startDate: Date = Date()) {
        self.goal = goal
        self.totalDays = totalDays
        self.days = days
        self.startDate = startDate
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.goal = try container.decode(String.self, forKey: .goal)
        let decodedDays = try container.decode([PlanDay].self, forKey: .days)
        self.totalDays = (try? container.decode(Int.self, forKey: .totalDays)) ?? decodedDays.count
        self.days = decodedDays.sorted { $0.day < $1.day }
        self.startDate = (try? container.decode(Date.self, forKey: .startDate)) ?? Date()
    }
}

enum AIProviderType: String, Codable, CaseIterable, Identifiable {
    case ollama
    case openAICompatible

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ollama: return "Ollama (Local & Free)"
        case .openAICompatible: return "OpenAI-Compatible API"
        }
    }
}

enum WidgetMode: String, Codable, CaseIterable {
    case desktopPinned
    case floating

    var label: String {
        switch self {
        case .desktopPinned: return "Pin to Desktop (Behind Windows)"
        case .floating: return "Float on Top"
        }
    }

    var shortLabel: String {
        switch self {
        case .desktopPinned: return "Desktop"
        case .floating: return "Floating"
        }
    }

    var iconName: String {
        switch self {
        case .desktopPinned: return "macwindow.on.rectangle"
        case .floating: return "pin.fill"
        }
    }
}

@MainActor
final class PlanStore: ObservableObject {
    @Published var roadmap: GoalRoadmap? {
        didSet { saveRoadmap() }
    }

    @Published var viewingDay: Int = 1

    @Published var widgetMode: WidgetMode {
        didSet {
            UserDefaults.standard.set(widgetMode.rawValue, forKey: Keys.widgetMode)
            onWindowConfigChanged?()
        }
    }

    @Published var isPositionLocked: Bool {
        didSet {
            UserDefaults.standard.set(isPositionLocked, forKey: Keys.isPositionLocked)
            onWindowConfigChanged?()
        }
    }

    @Published var hasCompletedOnboarding: Bool {
        didSet {
            UserDefaults.standard.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding)
        }
    }

    @Published var isVisible: Bool = true

    // AI Provider Settings
    @Published var providerType: AIProviderType {
        didSet { UserDefaults.standard.set(providerType.rawValue, forKey: Keys.providerType) }
    }
    @Published var ollamaBaseURL: String {
        didSet { UserDefaults.standard.set(ollamaBaseURL, forKey: Keys.ollamaBaseURL) }
    }
    @Published var ollamaModel: String {
        didSet { UserDefaults.standard.set(ollamaModel, forKey: Keys.ollamaModel) }
    }
    @Published var openAIBaseURL: String {
        didSet { UserDefaults.standard.set(openAIBaseURL, forKey: Keys.openAIBaseURL) }
    }
    @Published var openAIModel: String {
        didSet { UserDefaults.standard.set(openAIModel, forKey: Keys.openAIModel) }
    }
    @Published var openAIAPIKey: String {
        didSet { UserDefaults.standard.set(openAIAPIKey, forKey: Keys.openAIAPIKey) }
    }

    var aiConfig: AIProviderConfig {
        AIProviderConfig(
            providerType: providerType,
            ollamaBaseURL: ollamaBaseURL,
            ollamaModel: ollamaModel,
            openAIBaseURL: openAIBaseURL,
            openAIModel: openAIModel,
            openAIAPIKey: openAIAPIKey
        )
    }

    var onWindowConfigChanged: (() -> Void)?

    private enum Keys {
        static let widgetMode = "DayPlan.widgetMode"
        static let isPositionLocked = "DayPlan.isPositionLocked"
        static let hasCompletedOnboarding = "DayPlan.hasCompletedOnboarding"
        static let providerType = "DayPlan.providerType"
        static let ollamaBaseURL = "DayPlan.ollamaBaseURL"
        static let ollamaModel = "DayPlan.ollamaModel"
        static let openAIBaseURL = "DayPlan.openAIBaseURL"
        static let openAIModel = "DayPlan.openAIModel"
        static let openAIAPIKey = "DayPlan.openAIAPIKey"
    }

    private let fileURL: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent("DayPlan", isDirectory: true)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        self.fileURL = appDir.appendingPathComponent("roadmap.json")

        let ud = UserDefaults.standard
        self.widgetMode = ud.string(forKey: Keys.widgetMode).flatMap(WidgetMode.init(rawValue:)) ?? .desktopPinned
        self.isPositionLocked = ud.bool(forKey: Keys.isPositionLocked)
        self.hasCompletedOnboarding = ud.bool(forKey: Keys.hasCompletedOnboarding)

        self.providerType = ud.string(forKey: Keys.providerType).flatMap(AIProviderType.init(rawValue:)) ?? .ollama
        self.ollamaBaseURL = ud.string(forKey: Keys.ollamaBaseURL) ?? "http://localhost:11434"
        self.ollamaModel = ud.string(forKey: Keys.ollamaModel) ?? "llama3.2"
        self.openAIBaseURL = ud.string(forKey: Keys.openAIBaseURL) ?? "https://api.openai.com/v1"
        self.openAIModel = ud.string(forKey: Keys.openAIModel) ?? "gpt-4o-mini"
        self.openAIAPIKey = ud.string(forKey: Keys.openAIAPIKey) ?? ""

        loadRoadmap()
        self.viewingDay = todayDayNumber
    }

    var todayDayNumber: Int {
        guard let roadmap, !roadmap.days.isEmpty else { return 1 }
        let cal = Calendar.current
        let start = cal.startOfDay(for: roadmap.startDate)
        let now = cal.startOfDay(for: Date())
        let diff = cal.dateComponents([.day], from: start, to: now).day ?? 0
        return min(max(diff + 1, 1), max(roadmap.totalDays, roadmap.days.count))
    }

    var activeDay: PlanDay? {
        guard let roadmap else { return nil }
        return roadmap.days.first(where: { $0.day == viewingDay }) ?? roadmap.days.first
    }

    var isViewingToday: Bool {
        viewingDay == todayDayNumber
    }

    var remainingCountForActiveDay: Int {
        activeDay?.tasks.filter { !$0.completed }.count ?? 0
    }

    func setRoadmap(_ newRoadmap: GoalRoadmap) {
        var copy = newRoadmap
        copy.startDate = Date()
        roadmap = copy
        viewingDay = 1
    }

    func toggleTask(_ task: PlanTask) {
        guard var current = roadmap,
              let dayIndex = current.days.firstIndex(where: { $0.day == viewingDay }),
              let taskIndex = current.days[dayIndex].tasks.firstIndex(where: { $0.id == task.id }) else {
            return
        }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
            current.days[dayIndex].tasks[taskIndex].completed.toggle()
            roadmap = current
        }
    }

    func addTaskToActiveDay(_ rawTitle: String) {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var current = roadmap,
              let dayIndex = current.days.firstIndex(where: { $0.day == viewingDay }) else {
            return
        }
        withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
            current.days[dayIndex].tasks.append(PlanTask(title: trimmed))
            roadmap = current
        }
    }

    func deleteTask(_ task: PlanTask) {
        guard var current = roadmap,
              let dayIndex = current.days.firstIndex(where: { $0.day == viewingDay }) else {
            return
        }
        withAnimation(.easeOut(duration: 0.18)) {
            current.days[dayIndex].tasks.removeAll { $0.id == task.id }
            roadmap = current
        }
    }

    func goToToday() {
        viewingDay = todayDayNumber
    }

    func stepDay(_ delta: Int) {
        guard let roadmap, !roadmap.days.isEmpty else { return }
        let maxDay = max(roadmap.totalDays, roadmap.days.count)
        viewingDay = min(max(viewingDay + delta, 1), maxDay)
    }

    func toggleMode() {
        widgetMode = (widgetMode == .desktopPinned) ? .floating : .desktopPinned
    }

    private func loadRoadmap() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if FileManager.default.fileExists(atPath: fileURL.path),
           let data = try? Data(contentsOf: fileURL),
           let decoded = try? decoder.decode(GoalRoadmap.self, from: data) {
            self.roadmap = decoded
        }
    }

    private func saveRoadmap() {
        guard let roadmap else {
            try? FileManager.default.removeItem(at: fileURL)
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(roadmap) {
            try? data.write(to: fileURL, options: [.atomic])
        }
    }
}
