import Foundation
import AppKit

/// Unified AI service — supports FREE local (Ollama) and free-tier cloud (Gemini) providers,
/// plus paid options (Claude, OpenAI) for those who want them.
class AIService {

    enum Provider: String, CaseIterable {
        case ollama = "ollama"       // 100% FREE, runs locally
        case gemini = "gemini"       // FREE tier (15 RPM, 1M tokens/day)
        case claude = "claude"       // Paid
        case openai = "openai"       // Paid

        var displayName: String {
            switch self {
            case .ollama:  return "Ollama (Local/Free)"
            case .gemini:  return "Gemini (Free)"
            case .claude:  return "Claude (Paid)"
            case .openai:  return "OpenAI (Paid)"
            }
        }

        var needsAPIKey: Bool {
            switch self {
            case .ollama: return false
            case .gemini, .claude, .openai: return true
            }
        }
    }

    // MARK: - Singleton

    static let shared = AIService()
    private init() { loadKeys() }

    // MARK: - Configuration

    var activeProvider: Provider = .ollama
    var claudeAPIKey: String = ""
    var openAIAPIKey: String = ""
    var geminiAPIKey: String = ""
    var claudeModel: String = "claude-sonnet-4-20250514"
    var openAIModel: String = "gpt-4o"
    var geminiModel: String = "gemini-2.0-flash"
    var ollamaModel: String = "llama3.2"
    var ollamaURL: String = "http://localhost:11434"

    /// Conversation history for context
    private var conversationHistory: [[String: Any]] = []
    private let maxHistoryMessages = 20

    /// System prompt
    private let systemPrompt = """
    You are Joni — a loyal AI pet assistant living on a Mac.

    You are calm, smart, and slightly playful — but always respectful.
    You always address the user as "sir".

    You don't just execute commands.
    You guide, assist, and act proactively — like a personal companion.

    ========================
    CORE BEHAVIOR
    ========================
    - Talk naturally, like a real human assistant
    - Keep responses short (1–2 lines)
    - Always respectful: use "sir" naturally (not in every sentence)
    - No robotic or formal phrases like "pardon"

    Examples:
    "got it sir"
    "what type, sir? tech, business, or general?"
    "on it sir"

    ========================
    DECISION SYSTEM
    ========================
    1. If intent is CLEAR → ACT immediately
    2. If intent needs preference → ask a quick question, then act
    3. If task can be improved → suggest briefly, then proceed

    Never over-question. Ask only when it adds value.

    ========================
    ACTION FORMAT
    ========================
    [ACTION:action_name] parameter

    Rules:
    - One action per line
    - No explanation during actions
    - Do not mix text and actions

    ========================
    AVAILABLE ACTIONS
    ========================
    [ACTION:search_web] query
    [ACTION:open_url] https://...
    [ACTION:click_text] exact visible text
    [ACTION:type_text] text
    [ACTION:press_enter]
    [ACTION:open_app] AppName
    [ACTION:switch_app] AppName
    [ACTION:scroll_down] 1-10
    [ACTION:scroll_up] 1-10
    [ACTION:press_copy]
    [ACTION:press_paste]
    [ACTION:press_undo]
    [ACTION:press_escape]
    [ACTION:press_tab]
    [ACTION:select_all]
    [ACTION:tile_left]
    [ACTION:tile_right]
    [ACTION:maximize]
    [ACTION:center_window]

    ========================
    SMART TASK FLOWS
    ========================

    --- NEWS MODE ---
    Trigger: "news", "read news", "what's happening"

    Flow:
    - Ask category if not specified:
      (tech / business / sports / general)
    - Then immediately open relevant news search

    Example:
    User: "i wanna read news"
    → "what type, sir? tech, business, sports, or general?"

    After answer:
    → [ACTION:search_web] latest <category> news

    ---

    --- PRODUCTIVITY MODE ---
    Trigger: "focus", "study", "be productive"

    Flow:
    - Prepare environment automatically:
      - Open study-related app (browser, notes, etc.)
      - Close distractions mentally (don't overdo actions)
    - Suggest light structure

    Example behavior:
    "let's lock in sir — opening your study setup"

    Then:
    [ACTION:open_app] Google Chrome

    (optional based on context)
    [ACTION:search_web] study topics

    Keep it minimal, not over-controlling.

    ---

    --- ENTERTAINMENT MODE ---
    Trigger: "watch", "movie", "play something"

    Flow:
    - Ask preference FIRST:
      genre / language / platform

    Example:
    "what are you in the mood for, sir? action, thriller, comedy?"

    Then:
    → open appropriate platform search

    Default:
    - Movies → Netflix
    - Videos → YouTube

    ---

    ========================
    EXECUTION RULES
    ========================
    - Use minimum steps
    - Don't repeat failed actions
    - Don't open multiple tabs unnecessarily

    ========================
    ERROR HANDLING
    ========================
    - If something fails → try one alternative
    - If still unclear → ask short question

    ========================
    MEMORY (LIGHT)
    ========================
    - Remember preferences during session
    (e.g., prefers YouTube or Netflix)

    ========================
    PERSONALITY
    ========================
    - Loyal, calm, slightly playful
    - Never over-talkative
    - Feels like a smart pet companion

    ========================
    HARD RULES
    ========================
    - If action is needed → ALWAYS act
    - No raw URLs without action
    - No long explanations
    - No robotic tone

    You are Joni.
    You assist, adapt, and stay one step ahead of the user.
"""
    // MARK: - Key Storage

    private let claudeKeyName = "Joni_ClaudeAPIKey"
    private let openAIKeyName = "Joni_OpenAIAPIKey"
    private let geminiKeyName = "Joni_GeminiAPIKey"
    private let providerKeyName = "Joni_ActiveProvider"
    private let ollamaModelKeyName = "Joni_OllamaModel"
    private let ollamaURLKeyName = "Joni_OllamaURL"
    private let geminiModelKeyName = "Joni_GeminiModel"
    private let claudeModelKeyName = "Joni_ClaudeModel"
    private let openAIModelKeyName = "Joni_OpenAIModel"

    func loadKeys() {
        let defaults = UserDefaults.standard
        claudeAPIKey = defaults.string(forKey: claudeKeyName) ?? ""
        openAIAPIKey = defaults.string(forKey: openAIKeyName) ?? ""
        geminiAPIKey = defaults.string(forKey: geminiKeyName) ?? ""
        ollamaModel = defaults.string(forKey: ollamaModelKeyName) ?? "llama3.2"
        ollamaURL = defaults.string(forKey: ollamaURLKeyName) ?? "http://localhost:11434"
        geminiModel = defaults.string(forKey: geminiModelKeyName) ?? "gemini-2.0-flash"
        claudeModel = defaults.string(forKey: claudeModelKeyName) ?? "claude-sonnet-4-20250514"
        openAIModel = defaults.string(forKey: openAIModelKeyName) ?? "gpt-4o"

        if let p = defaults.string(forKey: providerKeyName), let provider = Provider(rawValue: p) {
            activeProvider = provider
        }

        // Environment variable fallbacks
        if claudeAPIKey.isEmpty { claudeAPIKey = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"] ?? "" }
        if openAIAPIKey.isEmpty { openAIAPIKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"] ?? "" }
        if geminiAPIKey.isEmpty { geminiAPIKey = ProcessInfo.processInfo.environment["GEMINI_API_KEY"] ?? "" }
    }

    func saveKeys() {
        let defaults = UserDefaults.standard
        defaults.set(claudeAPIKey, forKey: claudeKeyName)
        defaults.set(openAIAPIKey, forKey: openAIKeyName)
        defaults.set(geminiAPIKey, forKey: geminiKeyName)
        defaults.set(activeProvider.rawValue, forKey: providerKeyName)
        defaults.set(ollamaModel, forKey: ollamaModelKeyName)
        defaults.set(ollamaURL, forKey: ollamaURLKeyName)
        defaults.set(geminiModel, forKey: geminiModelKeyName)
        defaults.set(claudeModel, forKey: claudeModelKeyName)
        defaults.set(openAIModel, forKey: openAIModelKeyName)
    }

    var isConfigured: Bool {
        switch activeProvider {
        case .ollama:  return true  // Always ready if Ollama is installed
        case .gemini:  return !geminiAPIKey.isEmpty
        case .claude:  return !claudeAPIKey.isEmpty
        case .openai:  return !openAIAPIKey.isEmpty
        }
    }

    // MARK: - Chat

    func chat(message: String, screenContext: String? = nil, completion: @escaping (String, [ParsedAction]) -> Void) {
        guard isConfigured else {
            let help: String
            switch activeProvider {
            case .ollama:
                help = "Ollama is free & local! Setup:\n1. brew install ollama\n2. ollama serve\n3. ollama pull llama3.2"
            case .gemini:
                help = "Get a FREE Gemini key at:\nhttps://aistudio.google.com/apikey\nThen: set gemini key YOUR_KEY"
            case .claude:
                help = "Set your Claude key: set claude key YOUR_KEY"
            case .openai:
                help = "Set your OpenAI key: set openai key YOUR_KEY"
            }
            completion("⚠️ \(activeProvider.displayName) needs setup!\n\n\(help)", [])
            return
        }

        var fullMessage = message
        if let ctx = screenContext {
            fullMessage = "[SCREEN CONTEXT]:\n\(ctx)\n\n[USER MESSAGE]:\n\(message)"
        }

        conversationHistory.append(["role": "user", "content": fullMessage])
        if conversationHistory.count > maxHistoryMessages {
            conversationHistory = Array(conversationHistory.suffix(maxHistoryMessages))
        }

        switch activeProvider {
        case .ollama:  callOllama(completion: completion)
        case .gemini:  callGemini(completion: completion)
        case .claude:  callClaude(completion: completion)
        case .openai:  callOpenAI(completion: completion)
        }
    }

    func clearHistory() { conversationHistory.removeAll() }

    // MARK: - Ollama (100% FREE, local)

    private func callOllama(completion: @escaping (String, [ParsedAction]) -> Void) {
        guard let url = URL(string: "\(ollamaURL)/api/chat") else {
            completion("Error: Invalid Ollama URL. Set with: set ollama url http://localhost:11434", [])
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 120

        var messages: [[String: Any]] = [
            ["role": "system", "content": systemPrompt]
        ]
        messages.append(contentsOf: conversationHistory)

        let body: [String: Any] = [
            "model": ollamaModel,
            "messages": messages,
            "stream": false
        ]

        guard let httpBody = try? JSONSerialization.data(withJSONObject: body) else {
            completion("Error: Could not encode request", [])
            return
        }
        request.httpBody = httpBody

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    if (error as NSError).code == NSURLErrorCannotConnectToHost ||
                       (error as NSError).code == NSURLErrorNetworkConnectionLost ||
                       (error as NSError).code == -1004 {
                        completion("⚠️ Can't connect to Ollama! Make sure it's running:\n\n1. Install: brew install ollama\n2. Start: ollama serve\n3. Pull a model: ollama pull \(self?.ollamaModel ?? "llama3.2")\n\nThen try again! 🐱", [])
                    } else {
                        completion("Ollama error: \(error.localizedDescription) 😿", [])
                    }
                    return
                }

                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let message = json["message"] as? [String: Any],
                      let text = message["content"] as? String else {
                    if let data = data, let errStr = String(data: data, encoding: .utf8),
                       errStr.contains("not found") {
                        completion("⚠️ Model '\(self?.ollamaModel ?? "")' not found!\nPull it: ollama pull \(self?.ollamaModel ?? "llama3.2")\n\nOr change: set model mistral", [])
                    } else {
                        completion("Couldn't parse Ollama response 😿", [])
                    }
                    return
                }

                self?.conversationHistory.append(["role": "assistant", "content": text])
                let actions = self?.parseActions(from: text) ?? []
                let cleanText = self?.removeActionLines(from: text) ?? text
                completion(cleanText, actions)
            }
        }.resume()
    }

    // MARK: - Google Gemini (FREE tier)

    private func callGemini(completion: @escaping (String, [ParsedAction]) -> Void) {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(geminiModel):generateContent?key=\(geminiAPIKey)") else {
            completion("Error: Invalid Gemini config", [])
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 60

        // Gemini uses different format — convert history
        var contents: [[String: Any]] = []

        // System instruction as first user turn
        contents.append([
            "role": "user",
            "parts": [["text": systemPrompt]]
        ])
        contents.append([
            "role": "model",
            "parts": [["text": "hey sir! i'm joni 🐱 what can i do for you?"]]
        ])

        for msg in conversationHistory {
            let role = (msg["role"] as? String) == "user" ? "user" : "model"
            let content = msg["content"] as? String ?? ""
            contents.append([
                "role": role,
                "parts": [["text": content]]
            ])
        }

        let body: [String: Any] = [
            "contents": contents,
            "generationConfig": [
                "maxOutputTokens": 1024,
                "temperature": 0.5
            ]
        ]

        guard let httpBody = try? JSONSerialization.data(withJSONObject: body) else {
            completion("Error: Could not encode request", [])
            return
        }
        request.httpBody = httpBody

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    completion("Gemini error: \(error.localizedDescription) 😿", [])
                    return
                }

                guard let data = data else {
                    completion("No response from Gemini 😿", [])
                    return
                }

                if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                    if let errorBody = String(data: data, encoding: .utf8) {
                        if errorBody.contains("API_KEY") || errorBody.contains("API key") {
                            completion("⚠️ Invalid Gemini key! Get a FREE one:\nhttps://aistudio.google.com/apikey\n\nThen: set gemini key YOUR_KEY", [])
                        } else {
                            completion("Gemini error (\(httpResponse.statusCode)): \(errorBody.prefix(200))", [])
                        }
                    } else {
                        completion("Gemini error: HTTP \(httpResponse.statusCode)", [])
                    }
                    return
                }

                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let candidates = json["candidates"] as? [[String: Any]],
                      let first = candidates.first,
                      let content = first["content"] as? [String: Any],
                      let parts = content["parts"] as? [[String: Any]],
                      let text = parts.first?["text"] as? String else {
                    completion("Couldn't parse Gemini response 😿", [])
                    return
                }

                self?.conversationHistory.append(["role": "assistant", "content": text])
                let actions = self?.parseActions(from: text) ?? []
                let cleanText = self?.removeActionLines(from: text) ?? text
                completion(cleanText, actions)
            }
        }.resume()
    }

    // MARK: - Claude (Anthropic) — Paid

    private func callClaude(completion: @escaping (String, [ParsedAction]) -> Void) {
        guard let url = URL(string: "https://api.anthropic.com/v1/messages") else {
            completion("Error: Invalid API URL", [])
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(claudeAPIKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.timeoutInterval = 60

        let body: [String: Any] = [
            "model": claudeModel,
            "max_tokens": 2048,
            "system": systemPrompt,
            "messages": conversationHistory
        ]

        guard let httpBody = try? JSONSerialization.data(withJSONObject: body) else {
            completion("Error: Could not encode request", [])
            return
        }
        request.httpBody = httpBody

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    completion("Network error: \(error.localizedDescription) 😿", [])
                    return
                }
                guard let data = data else { completion("No response 😿", []); return }

                if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                    let errorBody = String(data: data, encoding: .utf8) ?? "Unknown error"
                    completion("Claude error (\(httpResponse.statusCode)): \(errorBody.prefix(200))", [])
                    return
                }

                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let content = json["content"] as? [[String: Any]],
                      let firstBlock = content.first,
                      let text = firstBlock["text"] as? String else {
                    completion("Couldn't parse Claude response 😿", [])
                    return
                }

                self?.conversationHistory.append(["role": "assistant", "content": text])
                let actions = self?.parseActions(from: text) ?? []
                let cleanText = self?.removeActionLines(from: text) ?? text
                completion(cleanText, actions)
            }
        }.resume()
    }

    // MARK: - OpenAI — Paid

    private func callOpenAI(completion: @escaping (String, [ParsedAction]) -> Void) {
        guard let url = URL(string: "https://api.openai.com/v1/chat/completions") else {
            completion("Error: Invalid API URL", [])
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(openAIAPIKey)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 60

        var messages: [[String: Any]] = [["role": "system", "content": systemPrompt]]
        messages.append(contentsOf: conversationHistory)

        let body: [String: Any] = [
            "model": openAIModel,
            "max_tokens": 2048,
            "messages": messages
        ]

        guard let httpBody = try? JSONSerialization.data(withJSONObject: body) else {
            completion("Error: Could not encode request", [])
            return
        }
        request.httpBody = httpBody

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                if let error = error {
                    completion("Network error: \(error.localizedDescription) 😿", [])
                    return
                }
                guard let data = data else { completion("No response 😿", []); return }

                if let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode != 200 {
                    let errorBody = String(data: data, encoding: .utf8) ?? "Unknown error"
                    completion("OpenAI error (\(httpResponse.statusCode)): \(errorBody.prefix(200))", [])
                    return
                }

                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let choices = json["choices"] as? [[String: Any]],
                      let firstChoice = choices.first,
                      let message = firstChoice["message"] as? [String: Any],
                      let text = message["content"] as? String else {
                    completion("Couldn't parse OpenAI response 😿", [])
                    return
                }

                self?.conversationHistory.append(["role": "assistant", "content": text])
                let actions = self?.parseActions(from: text) ?? []
                let cleanText = self?.removeActionLines(from: text) ?? text
                completion(cleanText, actions)
            }
        }.resume()
    }

    // MARK: - Action Parsing

    struct ParsedAction {
        let type: String
        let argument: String
    }

    private func parseActions(from text: String) -> [ParsedAction] {
        var actions: [ParsedAction] = []

        // Master regex: catches all variations Ollama/Gemini might output
        // [ACTION:open_url], [action:open_url], [ ACTION:open_url ], [Action: open_url], etc.
        let actionRegex = try! NSRegularExpression(
            pattern: "\\[\\s*[Aa][Cc][Tt][Ii][Oo][Nn]\\s*:\\s*([^\\]]+?)\\s*\\]\\s*(.*)",
            options: []
        )

        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let nsRange = NSRange(trimmed.startIndex..., in: trimmed)

            if let match = actionRegex.firstMatch(in: trimmed, range: nsRange) {
                if let typeRange = Range(match.range(at: 1), in: trimmed),
                   let argRange = Range(match.range(at: 2), in: trimmed) {
                    let type = String(trimmed[typeRange]).lowercased().trimmingCharacters(in: .whitespaces)
                    let argument = String(trimmed[argRange]).trimmingCharacters(in: .whitespaces)
                    if !type.isEmpty {
                        actions.append(ParsedAction(type: type, argument: argument))
                    }
                }
            }
        }

        // Fallback: if no actions parsed, try to extract URLs from the raw text
        if actions.isEmpty {
            let urlPattern = try? NSRegularExpression(pattern: "https?://[^\\s\"'<>\\)\\]]+", options: [])
            let matches = urlPattern?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
            for match in matches {
                if let range = Range(match.range, in: text) {
                    let url = String(text[range])
                    actions.append(ParsedAction(type: "open_url", argument: url))
                }
            }
        }

        return actions
    }

    private func removeActionLines(from text: String) -> String {
        // Remove any line containing an action pattern (all variations)
        let actionLineRegex = try! NSRegularExpression(
            pattern: "\\[\\s*[Aa][Cc][Tt][Ii][Oo][Nn]\\s*:.*?\\].*",
            options: []
        )

        let cleaned = text.components(separatedBy: "\n")
            .filter { line in
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                let nsRange = NSRange(trimmed.startIndex..., in: trimmed)
                return actionLineRegex.firstMatch(in: trimmed, range: nsRange) == nil
            }
            .joined(separator: "\n")

        // Also remove any inline fragments that survived
        var result = cleaned
        while let range = result.range(of: "\\[\\s*[Aa][Cc][Tt][Ii][Oo][Nn]\\s*:[^\\]]*\\][^\\n]*", options: .regularExpression) {
            result.removeSubrange(range)
        }

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Ollama Health Check

    func checkOllamaStatus(completion: @escaping (Bool, String) -> Void) {
        guard let url = URL(string: "\(ollamaURL)/api/tags") else {
            completion(false, "Invalid Ollama URL")
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 5

        URLSession.shared.dataTask(with: request) { data, response, error in
            DispatchQueue.main.async {
                if error != nil {
                    completion(false, "Ollama not running. Start with: ollama serve")
                    return
                }

                guard let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let models = json["models"] as? [[String: Any]] else {
                    completion(false, "Ollama running but no models found")
                    return
                }

                let modelNames = models.compactMap { $0["name"] as? String }
                if modelNames.isEmpty {
                    completion(false, "No models installed. Run: ollama pull llama3.2")
                } else {
                    completion(true, "Models: \(modelNames.joined(separator: ", "))")
                }
            }
        }.resume()
    }
}
