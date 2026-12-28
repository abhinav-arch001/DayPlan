import Foundation

enum AIAgentError: LocalizedError {
    case invalidURL
    case missingAPIKey
    case serverError(String)
    case emptyResponse
    case invalidJSON(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid AI provider URL. Check your Settings."
        case .missingAPIKey:
            return "API Key is required for the OpenAI-compatible provider."
        case .serverError(let message):
            return message
        case .emptyResponse:
            return "The AI returned an empty response."
        case .invalidJSON(let details):
            return "Could not parse the AI roadmap JSON: \(details)"
        }
    }
}

struct AIProviderConfig: Sendable {
    let providerType: AIProviderType
    let ollamaBaseURL: String
    let ollamaModel: String
    let openAIBaseURL: String
    let openAIModel: String
    let openAIAPIKey: String
}

struct AIAgentService {
    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 180
        return URLSession(configuration: config)
    }()

    func generateRoadmap(goal: String, days: Int, config: AIProviderConfig) async throws -> GoalRoadmap {
        if config.providerType == .gemini {
            return try await AIService.shared.generateRoadmap(goal: goal, days: days)
        }

        let systemPrompt = """
        You are an expert curriculum and productivity planner.
        Break the user's goal into a practical, actionable day-by-day roadmap for the exact number of days requested.
        Each day must have a concise theme and 2 to 4 concrete tasks.
        Return ONLY valid JSON matching this exact schema (no markdown, no extra text):
        {
          "goal": "string",
          "total_days": number,
          "days": [
            {
              "day": 1,
              "theme": "string",
              "tasks": [
                { "id": "uuid", "title": "string", "completed": false }
              ]
            }
          ]
        }
        """

        let userPrompt = "Goal: \(goal)\nTimeframe: \(days) days.\nGenerate all \(days) days in strict JSON."

        let rawText: String
        switch config.providerType {
        case .gemini:
            return try await AIService.shared.generateRoadmap(goal: goal, days: days)
        case .ollama:
            rawText = try await callOllama(
                baseURL: config.ollamaBaseURL,
                model: config.ollamaModel,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt
            )
        case .openAICompatible:
            rawText = try await callOpenAICompatible(
                baseURL: config.openAIBaseURL,
                apiKey: config.openAIAPIKey,
                model: config.openAIModel,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt
            )
        }

        return try parseRoadmapJSON(from: rawText, fallbackGoal: goal, fallbackDays: days)
    }

    func testConnection(config: AIProviderConfig) async throws -> String {
        switch config.providerType {
        case .gemini:
            return try await AIService.shared.testConnection()
        case .ollama:
            let base = config.ollamaBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            guard let url = URL(string: "\(base)/api/tags") else { throw AIAgentError.invalidURL }
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw AIAgentError.serverError("Ollama is not reachable at \(base). Make sure Ollama is running.")
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let models = json["models"] as? [[String: Any]] {
                let names = models.compactMap { $0["name"] as? String }
                if names.isEmpty {
                    return "Connected to Ollama, but no models installed yet. Run: ollama pull \(config.ollamaModel)"
                }
                return "Connected to Ollama (\(names.prefix(4).joined(separator: ", ")))"
            }
            return "Connected to Ollama."

        case .openAICompatible:
            let key = config.openAIAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { throw AIAgentError.missingAPIKey }
            let base = config.openAIBaseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
            guard let url = URL(string: "\(base)/models") else { throw AIAgentError.invalidURL }
            var req = URLRequest(url: url)
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            let (_, response) = try await session.data(for: req)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                throw AIAgentError.serverError("Endpoint returned HTTP \(code). Check Base URL and API Key.")
            }
            return "Connected to API endpoint."
        }
    }

    func generateOfflineSamplePlan(goal: String, days: Int) -> GoalRoadmap {
        let clampedDays = max(1, min(days, 60))
        let phases = [
            ("Foundations & Setup", [
                "Set up workspace, tools, and reference notes for \(goal)",
                "Review core concepts and define your daily 30-minute block",
                "Complete your first hands-on mini exercise"
            ]),
            ("Core Building Blocks", [
                "Study key patterns and write 3 small examples",
                "Practice solving problems without looking at notes",
                "Summarize key takeaways in your own words"
            ]),
            ("Applied Practice", [
                "Build a small end-to-end practice project",
                "Identify weak spots and drill them for 20 minutes",
                "Review and refactor yesterday's work"
            ]),
            ("Consolidation & Review", [
                "Test yourself with a timed challenge",
                "Teach or document what you learned so far",
                "Plan your next milestone"
            ])
        ]

        let planDays: [PlanDay] = (1...clampedDays).map { dayNum in
            let phase = phases[(dayNum - 1) * phases.count / clampedDays]
            let tasks = phase.1.map { PlanTask(title: $0) }
            return PlanDay(day: dayNum, theme: phase.0, tasks: tasks)
        }
        return GoalRoadmap(
            goal: goal,
            totalDays: clampedDays,
            days: planDays,
            startDate: Date(),
            sourceLabel: "Offline Default"
        )
    }

    private func callOllama(
        baseURL: String,
        model: String,
        systemPrompt: String,
        userPrompt: String
    ) async throws -> String {
        let base = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)/api/chat") else {
            throw AIAgentError.invalidURL
        }

        let payload: [String: Any] = [
            "model": model.trimmingCharacters(in: .whitespacesAndNewlines),
            "stream": false,
            "format": "json",
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt]
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw AIAgentError.serverError("Could not reach Ollama at \(base). Start Ollama or switch to an OpenAI-compatible API in Settings.")
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw AIAgentError.serverError("Ollama error (\(http.statusCode)): \(body)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let message = json["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AIAgentError.emptyResponse
        }
        return content
    }

    private func callOpenAICompatible(
        baseURL: String,
        apiKey: String,
        model: String,
        systemPrompt: String,
        userPrompt: String
    ) async throws -> String {
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else {
            throw AIAgentError.missingAPIKey
        }

        let base = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)/chat/completions") else {
            throw AIAgentError.invalidURL
        }

        let payload: [String: Any] = [
            "model": model.trimmingCharacters(in: .whitespacesAndNewlines),
            "temperature": 0.4,
            "response_format": ["type": "json_object"],
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt]
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(cleanKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            let body = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw AIAgentError.serverError("API error (\(http.statusCode)): \(body)")
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AIAgentError.emptyResponse
        }
        return content
    }

    private func parseRoadmapJSON(from rawText: String, fallbackGoal: String, fallbackDays: Int) throws -> GoalRoadmap {
        var cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}") {
            cleaned = String(cleaned[start...end])
        }

        guard let data = cleaned.data(using: .utf8) else {
            throw AIAgentError.emptyResponse
        }

        do {
            var decoded = try JSONDecoder().decode(GoalRoadmap.self, from: data)
            if decoded.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                decoded.goal = fallbackGoal
            }
            if decoded.totalDays <= 0 {
                decoded.totalDays = max(decoded.days.count, fallbackDays)
            }
            // Ensure unique task IDs even if the model returned placeholder strings
            decoded.days = decoded.days.map { day in
                var seen = Set<String>()
                let fixedTasks = day.tasks.map { task -> PlanTask in
                    if seen.contains(task.id) {
                        return PlanTask(id: UUID().uuidString, title: task.title, completed: task.completed)
                    }
                    seen.insert(task.id)
                    return task
                }
                return PlanDay(day: day.day, theme: day.theme, tasks: fixedTasks)
            }
            return decoded
        } catch {
            throw AIAgentError.invalidJSON(error.localizedDescription)
        }
    }
}
