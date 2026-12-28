import Foundation

enum AIServiceError: LocalizedError {
    case missingAPIKey
    case invalidURL
    case apiError(String)
    case emptyResponse
    case invalidJSON(String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "GEMINI_API_KEY was not found in environment or .env."
        case .invalidURL:
            return "Invalid Gemini API endpoint URL."
        case .apiError(let message):
            return message
        case .emptyResponse:
            return "Gemini returned an empty response."
        case .invalidJSON(let details):
            return "Failed to parse Gemini roadmap JSON: \(details)"
        }
    }
}

enum ChatRole: String, Sendable {
    case user
    case assistant
}

struct ChatMessage: Identifiable, Sendable {
    let id: UUID
    let role: ChatRole
    let text: String
    let timestamp: Date
    let roadmap: GoalRoadmap?

    init(
        id: UUID = UUID(),
        role: ChatRole,
        text: String,
        timestamp: Date = Date(),
        roadmap: GoalRoadmap? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.timestamp = timestamp
        self.roadmap = roadmap
    }
}

enum AIAskResponse: Sendable {
    case chat(message: String)
    case plan(roadmap: GoalRoadmap, modelUsed: String)
}

private struct GeminiEnvelope: Decodable {
    let type: String?
    let message: String?
}

struct AIService: Sendable {
    static let shared = AIService()

    private static let fallbackModels = [
        "gemini-3.5-flash-lite",
        "gemini-3.8-flash",
        "gemini-helium"
    ]

    private let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 180
        return URLSession(configuration: config)
    }()

    /// Reads GEMINI_API_KEY from process environment, app bundle `.env`, or local workspace `.env`.
    func loadGeminiAPIKey() -> String? {
        if let envKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !envKey.isEmpty {
            return envKey
        }

        let candidateURLs: [URL] = [
            Bundle.main.url(forResource: ".env", withExtension: nil),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(".env"),
            Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(".env")
        ].compactMap { $0 }

        for url in candidateURLs {
            if let contents = try? String(contentsOf: url, encoding: .utf8),
               let key = parseEnvValue(for: "GEMINI_API_KEY", in: contents) {
                return key
            }
        }
        return nil
    }

    func generateRoadmap(goal: String, days: Int) async throws -> GoalRoadmap {
        switch try await askOrGenerate(goal: goal, days: days) {
        case .plan(let roadmap, _):
            return roadmap
        case .chat(let message):
            throw AIServiceError.apiError(message)
        }
    }

    func askOrGenerate(goal: String, days: Int) async throws -> AIAskResponse {
        let singleTurn = [ChatMessage(role: .user, text: "Goal: \(goal)\nRequested timeframe: \(days) days.")]
        return try await askOrGenerate(messages: singleTurn, requestedDays: days)
    }

    func askOrGenerate(messages: [ChatMessage], requestedDays: Int) async throws -> AIAskResponse {
        guard let apiKey = loadGeminiAPIKey(), !apiKey.isEmpty else {
            throw AIServiceError.missingAPIKey
        }

        guard let encodedKey = apiKey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            throw AIServiceError.invalidURL
        }

        let latestUserText = messages.last(where: { $0.role == .user })?.text ?? "My Goal"

        let systemInstruction = """
        You are DayPlan AI, a friendly and practical goal-to-task planner.
        Evaluate the user's latest message in the context of the full conversation history:
        1. If the user types a greeting, small talk, or something too vague to be a concrete goal (for example: "hi", "hello", "hey", "help", "what can you do"), return ONLY valid JSON in this format:
        {
          "type": "chat",
          "message": "Friendly short reply asking what goal and timeframe they want to plan (e.g., Cover Python in 30 days)."
        }
        2. If the user provides an actual goal (or refines a goal from earlier in the conversation, such as "make it 14 days instead"), break it into a practical, actionable day-by-day schedule for the requested number of days (default \(requestedDays) days unless the user specifies another number in the conversation). Each day must have a concise theme and 2 to 4 concrete tasks with unique IDs like "day1-1", "day1-2". Return ONLY valid JSON in this format:
        {
          "type": "plan",
          "goal": "Concise goal title",
          "total_days": \(requestedDays),
          "days": [
            {
              "day": 1,
              "theme": "Setup & Variables",
              "tasks": [
                { "id": "day1-1", "title": "Install Python & VS Code", "completed": false },
                { "id": "day1-2", "title": "Practice variables and basic I/O", "completed": false }
              ]
            }
          ]
        }
        """

        let contentsPayload: [[String: Any]] = messages.enumerated().map { idx, msg in
            let geminiRole = (msg.role == .user) ? "user" : "model"
            let text = (idx == messages.count - 1 && msg.role == .user)
                ? "\(msg.text)\n[Default timeframe selector: \(requestedDays) days]"
                : msg.text
            return [
                "role": geminiRole,
                "parts": [
                    ["text": text]
                ]
            ]
        }

        let payload: [String: Any] = [
            "system_instruction": [
                "parts": [
                    ["text": systemInstruction]
                ]
            ],
            "contents": contentsPayload,
            "generationConfig": [
                "responseMimeType": "application/json",
                "temperature": 0.4
            ]
        ]

        let bodyData = try JSONSerialization.data(withJSONObject: payload)
        var lastError: Error = AIServiceError.emptyResponse

        for (index, model) in Self.fallbackModels.enumerated() {
            guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(encodedKey)") else {
                throw AIServiceError.invalidURL
            }

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = bodyData

            let (data, response) = try await session.data(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                let message = extractErrorMessage(from: data, statusCode: http.statusCode)
                lastError = AIServiceError.apiError("Gemini API error (\(http.statusCode)): \(message)")

                if (http.statusCode == 503 || http.statusCode == 429), index < Self.fallbackModels.count - 1 {
                    try await Task.sleep(nanoseconds: 1_500_000_000)
                    continue
                }
                throw lastError
            }

            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let candidates = json["candidates"] as? [[String: Any]],
                  let firstCandidate = candidates.first,
                  let content = firstCandidate["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]],
                  let rawText = parts.first?["text"] as? String else {
                throw AIServiceError.emptyResponse
            }

            return try decodeAskResponse(
                from: rawText,
                fallbackGoal: latestUserText,
                fallbackDays: requestedDays,
                modelUsed: model
            )
        }

        throw lastError
    }

    func testConnection() async throws -> String {
        guard let apiKey = loadGeminiAPIKey(), !apiKey.isEmpty else {
            throw AIServiceError.missingAPIKey
        }
        guard let encodedKey = apiKey.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite?key=\(encodedKey)") else {
            throw AIServiceError.invalidURL
        }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw AIServiceError.apiError("Gemini connection failed: \(body)")
        }
        return "Connected to Google Gemini (gemini-3.5-flash-lite)."
    }

    private func extractErrorMessage(from data: Data, statusCode: Int) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let err = json["error"] as? [String: Any],
           let msg = err["message"] as? String {
            return msg
        }
        return String(data: data, encoding: .utf8) ?? "HTTP \(statusCode)"
    }

    private func decodeAskResponse(
        from rawText: String,
        fallbackGoal: String,
        fallbackDays: Int,
        modelUsed: String
    ) throws -> AIAskResponse {
        var cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}") {
            cleaned = String(cleaned[start...end])
        }
        guard let data = cleaned.data(using: .utf8) else {
            throw AIServiceError.emptyResponse
        }

        if let envelope = try? JSONDecoder().decode(GeminiEnvelope.self, from: data),
           envelope.type?.lowercased() == "chat" {
            let reply = envelope.message?.trimmingCharacters(in: .whitespacesAndNewlines)
            return .chat(
                message: (reply?.isEmpty == false)
                    ? reply!
                    : "Hi! What goal and timeframe would you like me to plan? (e.g., Cover Python in 30 days)"
            )
        }

        do {
            var decoded = try JSONDecoder().decode(GoalRoadmap.self, from: data)
            if decoded.goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                decoded.goal = fallbackGoal
            }
            if decoded.totalDays <= 0 {
                decoded.totalDays = max(decoded.days.count, fallbackDays)
            }
            decoded.sourceLabel = "Generated by Gemini (\(modelUsed))"
            return .plan(roadmap: decoded, modelUsed: modelUsed)
        } catch {
            throw AIServiceError.invalidJSON(error.localizedDescription)
        }
    }

    private func parseEnvValue(for key: String, in contents: String) -> String? {
        for rawLine in contents.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            let parts = line.split(separator: "=", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let parsedKey = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
            if parsedKey == key {
                return String(parts[1])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            }
        }
        return nil
    }
}
