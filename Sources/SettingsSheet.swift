import SwiftUI

struct SettingsSheet: View {
    @ObservedObject var store: PlanStore
    @Environment(\.dismiss) private var dismiss

    @State private var isTesting = false
    @State private var testResult: String?
    @State private var testSucceeded = false

    private let agent = AIAgentService()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("AI Provider Settings", systemImage: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }

            Picker("Provider", selection: $store.providerType) {
                ForEach(AIProviderType.allCases) { provider in
                    Text(provider.displayName).tag(provider)
                }
            }
            .pickerStyle(.segmented)

            if store.providerType == .gemini {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Using Google Gemini 3.5 Flash Lite via GEMINI_API_KEY from .env / environment.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Text(AIService.shared.loadGeminiAPIKey() != nil ? "API key loaded from .env." : "GEMINI_API_KEY not found in .env.")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(AIService.shared.loadGeminiAPIKey() != nil ? .green : .red)
                }
            } else if store.providerType == .ollama {
                VStack(alignment: .leading, spacing: 10) {
                    labeledField("Ollama Base URL", text: $store.ollamaBaseURL, placeholder: "http://localhost:11434")
                    labeledField("Model Name", text: $store.ollamaModel, placeholder: "llama3.2 or qwen2.5")
                    Text("Runs locally and free via Ollama. Make sure Ollama is running and the model is pulled.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    labeledField("Base URL", text: $store.openAIBaseURL, placeholder: "https://api.openai.com/v1")
                    labeledField("Model Name", text: $store.openAIModel, placeholder: "gpt-4o-mini")

                    VStack(alignment: .leading, spacing: 4) {
                        Text("API Key")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        SecureField("sk-...", text: $store.openAIAPIKey)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5))
                    }

                    Text("Works with OpenAI, OpenRouter, Groq, or any OpenAI-compatible /chat/completions endpoint.")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                Button {
                    runConnectionTest()
                } label: {
                    if isTesting {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Testing...")
                        }
                    } else {
                        Text("Test Connection")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(isTesting)

                if let testResult {
                    Text(testResult)
                        .font(.system(size: 11.5))
                        .foregroundStyle(testSucceeded ? .green : .red)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(width: 380, height: 320)
    }

    private func labeledField(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12.5))
        }
    }

    private func runConnectionTest() {
        isTesting = true
        testResult = nil
        let config = store.aiConfig
        Task {
            do {
                let message = try await agent.testConnection(config: config)
                await MainActor.run {
                    testSucceeded = true
                    testResult = message
                    isTesting = false
                }
            } catch {
                await MainActor.run {
                    testSucceeded = false
                    testResult = error.localizedDescription
                    isTesting = false
                }
            }
        }
    }
}
