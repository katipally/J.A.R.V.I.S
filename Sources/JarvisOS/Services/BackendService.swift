import Foundation

/// HTTP client for the Jarvis backend REST API.
final class BackendService: Sendable {

    static let shared = BackendService()

    let baseURL: URL
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    private init(baseURL: URL = BackendConfig.baseURL) {
        self.baseURL = baseURL
        self.decoder = BackendConfig.decoder
        self.encoder = BackendConfig.encoder
    }

    // MARK: - Health

    struct HealthResponse: Decodable {
        let status: String
        let version: String?
        let provider: String?
        let model: String?
    }

    func healthCheck() async throws -> HealthResponse {
        try await get("/health")
    }

    // MARK: - Conversations

    func listConversations(limit: Int = 50, offset: Int = 0) async throws -> [Conversation] {
        try await get("/conversations/?limit=\(limit)&offset=\(offset)")
    }

    func createConversation(title: String? = nil, directory: String? = nil) async throws -> Conversation {
        let body = CreateConversationRequest(title: title ?? "New Conversation", modelProvider: nil, modelName: nil, directory: directory)
        return try await post("/conversations/", body: body)
    }

    func getConversation(id: String) async throws -> Conversation {
        try await get("/conversations/\(id)")
    }

    func updateConversation(id: String, title: String? = nil, isPinned: Bool? = nil, isArchived: Bool? = nil) async throws {
        struct UpdateBody: Encodable {
            let title: String?
            let is_pinned: Bool?
            let is_archived: Bool?
        }
        let body = UpdateBody(title: title, is_pinned: isPinned, is_archived: isArchived)
        let _: [String: AnyCodable] = try await put("/conversations/\(id)", body: body)
    }

    func deleteConversation(id: String) async throws {
        try await deleteRequest("/conversations/\(id)")
    }

    struct GenerateTitleResponse: Decodable { let title: String }

    func generateConversationTitle(id: String) async throws -> String {
        let resp: GenerateTitleResponse = try await postEmpty("/conversations/\(id)/generate-title")
        return resp.title
    }

    // MARK: - Chat

    func sendChat(_ request: ChatSendRequest) async throws -> ChatSendResponse {
        try await post("/chat/send", body: request)
    }

    func stopChat(conversationId: String) async throws {
        struct StopResponse: Decodable { let status: String }
        let _: StopResponse = try await postEmpty("/chat/stop/\(conversationId)")
    }

    // MARK: - HITL

    struct HITLResponseBody: Encodable {
        let conversation_id: String
        let tool_call_id: String
        let hitl_id: String
        let approved: Bool
        let feedback: String?
    }

    struct HITLResult: Decodable {
        let status: String
    }

    func respondToHITL(conversationId: String, toolCallId: String, hitlId: String, approved: Bool, feedback: String? = nil) async throws -> HITLResult {
        let body = HITLResponseBody(
            conversation_id: conversationId,
            tool_call_id: toolCallId,
            hitl_id: hitlId,
            approved: approved,
            feedback: feedback
        )
        return try await post("/hitl/respond", body: body)
    }

    // MARK: - Models

    struct ModelInfo: Decodable, Identifiable {
        let id: String
        let name: String
        let sizeGb: Double?
        let parameterSize: String?
        let quantization: String?
        let family: String?

        enum CodingKeys: String, CodingKey {
            case id, name, family, quantization
            case sizeGb = "size_gb"
            case parameterSize = "parameter_size"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            name = (try? c.decode(String.self, forKey: .name)) ?? ""
            sizeGb = try c.decodeIfPresent(Double.self, forKey: .sizeGb)
            parameterSize = try c.decodeIfPresent(String.self, forKey: .parameterSize)
            quantization = try c.decodeIfPresent(String.self, forKey: .quantization)
            family = try c.decodeIfPresent(String.self, forKey: .family)
        }
    }

    struct ModelsResponse: Decodable {
        let provider: String
        let models: [ModelInfo]
    }

    func fetchModels(provider: String, search: String? = nil) async throws -> [ModelInfo] {
        var path = "/models/\(provider)"
        if let search, !search.isEmpty {
            path += "?search=\(search.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? search)"
        }
        let response: ModelsResponse = try await get(path)
        return response.models
    }

    // MARK: - Settings

    struct AppSettings: Codable {
        let modelProvider: String?
        let modelName: String?
        let apiKeySet: Bool?
        let ollamaUrl: String?

        enum CodingKeys: String, CodingKey {
            case modelProvider = "model_provider"
            case modelName = "model_name"
            case apiKeySet = "api_key_set"
            case ollamaUrl = "ollama_url"
        }
    }

    func getSettings() async throws -> AppSettings {
        try await get("/settings/")
    }

    struct UpdateSettingsBody: Encodable {
        let model_provider: String?
        let model_name: String?
        let api_key: String?
        let ollama_url: String?
    }

    func updateSettings(provider: String? = nil, model: String? = nil, apiKey: String? = nil, ollamaUrl: String? = nil) async throws {
        let body = UpdateSettingsBody(
            model_provider: provider,
            model_name: model,
            api_key: apiKey,
            ollama_url: ollamaUrl
        )
        struct Resp: Decodable { let status: String }
        let _: Resp = try await put("/settings/", body: body)
    }

    // MARK: - HTTP helpers

    private func get<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw BackendError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)
        return try decoder.decode(T.self, from: data)
    }

    private func post<B: Encodable, T: Decodable>(_ path: String, body: B) async throws -> T {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw BackendError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try encoder.encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)
        return try decoder.decode(T.self, from: data)
    }

    private func postEmpty<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw BackendError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)
        return try decoder.decode(T.self, from: data)
    }

    private func put<B: Encodable, T: Decodable>(_ path: String, body: B) async throws -> T {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw BackendError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try encoder.encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)
        return try decoder.decode(T.self, from: data)
    }

    private func deleteRequest(_ path: String) async throws {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw BackendError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"

        let (data, response) = try await URLSession.shared.data(for: request)
        try validateResponse(response, data: data)
    }

    private func validateResponse(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw BackendError.httpError(statusCode: http.statusCode, body: body)
        }
    }
}

/// Type-erased Codable for generic JSON responses.
struct AnyCodable: Codable {
    let value: Any

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let str = try? container.decode(String.self) {
            value = str
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let bool = try? container.decode(Bool.self) {
            value = bool
        } else {
            value = ""
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if let str = value as? String {
            try container.encode(str)
        } else if let int = value as? Int {
            try container.encode(int)
        } else if let bool = value as? Bool {
            try container.encode(bool)
        }
    }
}
