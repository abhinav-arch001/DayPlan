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
    var sourceLabel: String?

    enum CodingKeys: String, CodingKey {
        case goal
        case totalDays = "total_days"
        case days
        case startDate = "start_date"
        case sourceLabel = "source_label"
    }

    init(goal: String, totalDays: Int, days: [PlanDay], startDate: Date = Date(), sourceLabel: String? = nil) {
        self.goal = goal
        self.totalDays = totalDays
        self.days = days
        self.startDate = startDate
        self.sourceLabel = sourceLabel
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.goal = try container.decode(String.self, forKey: .goal)
        let decodedDays = try container.decode([PlanDay].self, forKey: .days)
        self.totalDays = (try? container.decode(Int.self, forKey: .totalDays)) ?? decodedDays.count
        self.days = decodedDays.sorted { $0.day < $1.day }
        self.startDate = (try? container.decode(Date.self, forKey: .startDate)) ?? Date()
        self.sourceLabel = try? container.decode(String.self, forKey: .sourceLabel)
    }
}

enum AIProviderType: String, Codable, CaseIterable, Identifiable {
    case gemini
    case ollama
    case openAICompatible

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gemini: return "Google Gemini (3.5 Flash Lite)"
        case .ollama: return "Ollama (Local & Free)"
        case .openAICompatible: return "OpenAI-Compatible API"
        }
    }
}

enum BoardTheme: String, Codable, CaseIterable, Identifiable {
    case transparent
    case white
    case black
    case pink
    case blue
    case champagne

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .transparent: return "Transparent"
        case .white: return "White"
        case .black: return "Black"
        case .pink: return "Pink"
        case .blue: return "Blue"
        case .champagne: return "Champagne"
        }
    }

    var swatchColor: Color {
        switch self {
        case .transparent: return Color.white.opacity(0.22)
        case .white: return Color(red: 0.96, green: 0.96, blue: 0.97)
        case .black: return Color(red: 0.08, green: 0.09, blue: 0.12)
        case .pink: return Color(red: 0.94, green: 0.56, blue: 0.72)
        case .blue: return Color(red: 0.36, green: 0.62, blue: 0.96)
        case .champagne: return Color(red: 0.85, green: 0.73, blue: 0.48)
        }
    }

    var tintOverlay: Color {
        switch self {
        case .transparent: return Color.clear
        case .white: return Color.white
        case .black: return Color(red: 0.05, green: 0.055, blue: 0.08)
        case .pink: return Color(red: 0.95, green: 0.50, blue: 0.68)
        case .blue: return Color(red: 0.22, green: 0.50, blue: 0.92)
        case .champagne: return Color(red: 0.85, green: 0.73, blue: 0.48)
        }
    }

    var prefersDarkText: Bool {
        self == .white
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
        didSet {
            saveRoadmap()
            if let roadmap {
                onRoadmapChanged?(roadmap)
            }
        }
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

    @Published var boardTheme: BoardTheme {
        didSet {
            UserDefaults.standard.set(boardTheme.rawValue, forKey: Keys.boardTheme)
        }
    }

    @Published var boardOpacity: Double {
        didSet {
            UserDefaults.standard.set(boardOpacity, forKey: Keys.boardOpacity)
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
    var onRoadmapChanged: ((GoalRoadmap) -> Void)?

    private enum Keys {
        static let widgetMode = "DayPlan.widgetMode"
        static let isPositionLocked = "DayPlan.isPositionLocked"
        static let hasCompletedOnboarding = "DayPlan.hasCompletedOnboarding"
        static let boardTheme = "DayPlan.boardTheme"
        static let boardOpacity = "DayPlan.boardOpacity"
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
        self.boardTheme = ud.string(forKey: Keys.boardTheme).flatMap(BoardTheme.init(rawValue:)) ?? .transparent
        let savedOpacity = ud.double(forKey: Keys.boardOpacity)
        self.boardOpacity = savedOpacity > 0 ? savedOpacity : 0.72

        self.providerType = ud.string(forKey: Keys.providerType).flatMap(AIProviderType.init(rawValue:)) ?? .gemini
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

    func updateTaskTitle(_ task: PlanTask, title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              var current = roadmap,
              let dayIndex = current.days.firstIndex(where: { $0.day == viewingDay }),
              let taskIndex = current.days[dayIndex].tasks.firstIndex(where: { $0.id == task.id }) else {
            return
        }
        current.days[dayIndex].tasks[taskIndex].title = trimmed
        roadmap = current
    }

    func moveTask(from source: IndexSet, to destination: Int) {
        guard var current = roadmap,
              let dayIndex = current.days.firstIndex(where: { $0.day == viewingDay }) else {
            return
        }
        current.days[dayIndex].tasks.move(fromOffsets: source, toOffset: destination)
        roadmap = current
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
