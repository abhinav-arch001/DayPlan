import Foundation

/// Central configuration for Supabase Auth, Database, and Storage.
struct SupabaseConfig: Sendable {
    static let projectURL: String = "https://ymakmejuzrdmteotpomo.supabase.co"
    static let anonKey: String = "sb_publishable_hW2vdB_Qyh_si2jxEo753g_0b52Wcd4"

    static var isConfigured: Bool {
        !projectURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !anonKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum SupabaseAuthError: LocalizedError {
    case notConfigured
    case invalidURL
    case confirmationRequired(String)
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Supabase is not linked yet. Provide your Supabase URL and Key to activate Sign In & Register."
        case .invalidURL:
            return "Invalid Supabase Project URL."
        case .confirmationRequired(let message):
            return message
        case .serverError(let message):
            return message
        }
    }
}

struct SupabaseSession: Codable, Sendable {
    let accessToken: String
    let refreshToken: String?
    let userId: String?
    let userEmail: String
}

@MainActor
final class AuthStore: ObservableObject {
    @Published var currentSession: SupabaseSession?
    @Published var isAuthenticated: Bool = false

    private let sessionKey = "DayPlan.supabaseSession"
    private let sessionFileURL: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let appDir = appSupport.appendingPathComponent("DayPlan", isDirectory: true)
        try? FileManager.default.createDirectory(at: appDir, withIntermediateDirectories: true)
        self.sessionFileURL = appDir.appendingPathComponent("session.json")

        loadSavedSession()
        if isAuthenticated {
            Task { await refreshSessionIfNeeded() }
        }
    }

    func signIn(email: String, password: String) async throws {
        guard SupabaseConfig.isConfigured else {
            throw SupabaseAuthError.notConfigured
        }
        let session = try await performAuthRequest(
            endpoint: "/auth/v1/token?grant_type=password",
            email: email,
            password: password,
            isSignUp: false
        )
        saveSession(session)
    }

    func register(email: String, password: String) async throws {
        guard SupabaseConfig.isConfigured else {
            throw SupabaseAuthError.notConfigured
        }
        let session = try await performAuthRequest(
            endpoint: "/auth/v1/signup",
            email: email,
            password: password,
            isSignUp: true
        )
        saveSession(session)
    }

    /// Sends a password reset email / recovery code via Supabase `/auth/v1/recover`.
    func sendPasswordReset(email: String) async throws {
        guard SupabaseConfig.isConfigured else { throw SupabaseAuthError.notConfigured }
        let base = SupabaseConfig.projectURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)/auth/v1/recover") else {
            throw SupabaseAuthError.invalidURL
        }

        var request = makeBaseRequest(url: url, method: "POST")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["email": email])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(data: data, response: response, fallback: "Could not send password reset email.")
    }

    /// Confirms signup or recovery using either a pasted Supabase redirect URL or an OTP/token code.
    func confirmWithCodeOrLink(email: String, codeOrLink: String, type: String = "signup") async throws {
        guard SupabaseConfig.isConfigured else { throw SupabaseAuthError.notConfigured }
        let trimmed = codeOrLink.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw SupabaseAuthError.serverError("Paste your confirmation code or link.")
        }

        // Case 1: User pasted a redirect URL containing #access_token=...
        if let parsed = extractFragmentOrQueryParams(from: trimmed) {
            if let accessToken = parsed["access_token"], !accessToken.isEmpty {
                let user = try await fetchUser(accessToken: accessToken)
                let session = SupabaseSession(
                    accessToken: accessToken,
                    refreshToken: parsed["refresh_token"],
                    userId: user.id,
                    userEmail: user.email ?? email
                )
                saveSession(session)
                return
            }

            if let tokenHash = parsed["token_hash"], !tokenHash.isEmpty {
                let linkType = parsed["type"] ?? type
                let session = try await verifyToken(payload: [
                    "token_hash": tokenHash,
                    "type": linkType
                ], fallbackEmail: email)
                saveSession(session)
                return
            }

            if let token = parsed["token"], !token.isEmpty {
                let linkType = parsed["type"] ?? type
                let session = try await verifyToken(payload: [
                    "email": email,
                    "token": token,
                    "type": linkType
                ], fallbackEmail: email)
                saveSession(session)
                return
            }
        }

        // Case 2: User pasted a raw 6-digit OTP or verification code
        let session = try await verifyToken(payload: [
            "email": email,
            "token": trimmed,
            "type": type
        ], fallbackEmail: email)
        saveSession(session)
    }

    /// Verifies a recovery code/link and updates the user's password.
    func completePasswordReset(email: String, codeOrLink: String, newPassword: String) async throws {
        try await confirmWithCodeOrLink(email: email, codeOrLink: codeOrLink, type: "recovery")
        guard let token = currentSession?.accessToken, !token.isEmpty else {
            throw SupabaseAuthError.serverError("Recovery verified, but no active session token was returned.")
        }

        let base = SupabaseConfig.projectURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)/auth/v1/user") else {
            throw SupabaseAuthError.invalidURL
        }

        var request = makeBaseRequest(url: url, method: "PUT", bearer: token)
        request.httpBody = try JSONSerialization.data(withJSONObject: ["password": newPassword])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(data: data, response: response, fallback: "Failed to update password.")
    }

    func signOut() {
        currentSession = nil
        isAuthenticated = false
        UserDefaults.standard.removeObject(forKey: sessionKey)
        try? FileManager.default.removeItem(at: sessionFileURL)
    }

    /// Refreshes the Supabase access token using the stored refresh token without ever logging the user out on offline/transient errors.
    func refreshSessionIfNeeded() async {
        guard SupabaseConfig.isConfigured,
              let refreshToken = currentSession?.refreshToken,
              !refreshToken.isEmpty else { return }

        let base = SupabaseConfig.projectURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)/auth/v1/token?grant_type=refresh_token") else { return }

        var request = makeBaseRequest(url: url, method: "POST")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["refresh_token": refreshToken])

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let newAccess = json["access_token"] as? String,
              !newAccess.isEmpty else {
            return
        }

        let newRefresh = (json["refresh_token"] as? String) ?? refreshToken
        let userDict = json["user"] as? [String: Any]
        let updated = SupabaseSession(
            accessToken: newAccess,
            refreshToken: newRefresh,
            userId: (userDict?["id"] as? String) ?? currentSession?.userId,
            userEmail: (userDict?["email"] as? String) ?? currentSession?.userEmail ?? ""
        )
        saveSession(updated)
    }

    /// Saves the active GoalRoadmap to Supabase Postgres (`public.roadmaps` table) when authenticated.
    func syncRoadmapToCloud(_ roadmap: GoalRoadmap) async throws {
        guard let session = currentSession, !session.accessToken.isEmpty else { return }
        let base = SupabaseConfig.projectURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)/rest/v1/roadmaps?on_conflict=user_id") else {
            throw SupabaseAuthError.invalidURL
        }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let roadmapData = try encoder.encode(roadmap)
        let roadmapJSONObject = try JSONSerialization.jsonObject(with: roadmapData)

        var row: [String: Any] = [
            "goal": roadmap.goal,
            "total_days": roadmap.totalDays,
            "roadmap_json": roadmapJSONObject,
            "updated_at": ISO8601DateFormatter().string(from: Date())
        ]
        if let userId = session.userId {
            row["user_id"] = userId
        }

        var request = makeBaseRequest(url: url, method: "POST", bearer: session.accessToken)
        request.setValue("resolution=merge-duplicates", forHTTPHeaderField: "Prefer")
        request.httpBody = try JSONSerialization.data(withJSONObject: row)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(data: data, response: response, fallback: "Cloud sync failed.")
    }

    private func verifyToken(payload: [String: Any], fallbackEmail: String) async throws -> SupabaseSession {
        let base = SupabaseConfig.projectURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)/auth/v1/verify") else {
            throw SupabaseAuthError.invalidURL
        }

        var request = makeBaseRequest(url: url, method: "POST")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(data: data, response: response, fallback: "Invalid or expired verification code/link.")

        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let accessToken = (json["access_token"] as? String) ?? ""
        let refreshToken = json["refresh_token"] as? String
        let userDict = json["user"] as? [String: Any]
        let userId = userDict?["id"] as? String
        let userEmail = (userDict?["email"] as? String) ?? fallbackEmail

        return SupabaseSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            userId: userId,
            userEmail: userEmail
        )
    }

    private func fetchUser(accessToken: String) async throws -> (id: String?, email: String?) {
        let base = SupabaseConfig.projectURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)/auth/v1/user") else {
            throw SupabaseAuthError.invalidURL
        }
        let request = makeBaseRequest(url: url, method: "GET", bearer: accessToken)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(data: data, response: response, fallback: "Could not verify user session.")
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        return (json["id"] as? String, json["email"] as? String)
    }

    private func performAuthRequest(
        endpoint: String,
        email: String,
        password: String,
        isSignUp: Bool
    ) async throws -> SupabaseSession {
        let base = SupabaseConfig.projectURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(base)\(endpoint)") else {
            throw SupabaseAuthError.invalidURL
        }

        var request = makeBaseRequest(url: url, method: "POST")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["email": email, "password": password])

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateHTTP(data: data, response: response, fallback: "Authentication failed.")

        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let accessToken = (json["access_token"] as? String) ?? ""
        let refreshToken = json["refresh_token"] as? String
        let userDict = json["user"] as? [String: Any]
        let userId = userDict?["id"] as? String

        if isSignUp && accessToken.isEmpty {
            throw SupabaseAuthError.confirmationRequired(
                "Account created! Paste the confirmation code or link from your email below."
            )
        }

        return SupabaseSession(
            accessToken: accessToken,
            refreshToken: refreshToken,
            userId: userId,
            userEmail: email
        )
    }

    private func makeBaseRequest(url: URL, method: String, bearer: String? = nil) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(SupabaseConfig.anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(bearer ?? SupabaseConfig.anonKey)", forHTTPHeaderField: "Authorization")
        return request
    }

    private func validateHTTP(data: Data, response: URLResponse, fallback: String) throws {
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let msg = (json["error_description"] as? String) ?? (json["msg"] as? String) ?? (json["message"] as? String) {
                throw SupabaseAuthError.serverError(msg)
            }
            throw SupabaseAuthError.serverError("\(fallback) (HTTP \(http.statusCode))")
        }
    }

    private func extractFragmentOrQueryParams(from input: String) -> [String: String]? {
        guard input.contains("://") || input.contains("access_token=") || input.contains("token_hash=") else {
            return nil
        }
        var params: [String: String] = [:]
        let normalized = input.replacingOccurrences(of: "#", with: "&")
        if let components = URLComponents(string: normalized.contains("://") ? normalized : "https://placeholder.local?\(normalized)") {
            for item in components.queryItems ?? [] {
                if let value = item.value {
                    params[item.name] = value
                }
            }
        }
        if let url = URL(string: input), let fragment = url.fragment {
            for pair in fragment.split(separator: "&") {
                let parts = pair.split(separator: "=", maxSplits: 1)
                if parts.count == 2 {
                    params[String(parts[0])] = String(parts[1]).removingPercentEncoding ?? String(parts[1])
                }
            }
        }
        return params.isEmpty ? nil : params
    }

    private func saveSession(_ session: SupabaseSession) {
        currentSession = session
        isAuthenticated = !session.accessToken.isEmpty
        if let data = try? JSONEncoder().encode(session) {
            UserDefaults.standard.set(data, forKey: sessionKey)
            try? data.write(to: sessionFileURL, options: [.atomic])
        }
    }

    private func loadSavedSession() {
        let data = (try? Data(contentsOf: sessionFileURL)) ?? UserDefaults.standard.data(forKey: sessionKey)
        guard let data,
              let session = try? JSONDecoder().decode(SupabaseSession.self, from: data) else {
            return
        }
        currentSession = session
        isAuthenticated = !session.accessToken.isEmpty
    }
}
