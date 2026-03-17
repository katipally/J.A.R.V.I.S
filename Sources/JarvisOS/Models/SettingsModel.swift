import Foundation

// MARK: - Provider config

struct ProviderConfig: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let provider: String
    let baseUrl: String?
    let modelName: String?
    let isActive: Bool
    let createdAt: Date
    let hasApiKey: Bool

    enum CodingKeys: String, CodingKey {
        case id, provider
        case baseUrl   = "base_url"
        case modelName = "model_name"
        case isActive  = "is_active"
        case createdAt = "created_at"
        case hasApiKey = "has_api_key"
    }
}

struct CreateProviderConfig: Encodable, Sendable {
    let provider: String
    let apiKey: String?
    let baseUrl: String?
    let modelName: String?

    enum CodingKeys: String, CodingKey {
        case provider
        case apiKey  = "api_key"
        case baseUrl = "base_url"
        case modelName = "model_name"
    }
}

// MARK: - Model info

struct ModelInfo: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let name: String
    let provider: String
    let isReasoningModel: Bool
    let parameterSize: String?
    let quantizationLevel: String?
    let family: String?
    let sizeBytes: Int?

    enum CodingKeys: String, CodingKey {
        case id, name, provider, family
        case isReasoningModel = "is_reasoning_model"
        case parameterSize = "parameter_size"
        case quantizationLevel = "quantization_level"
        case sizeBytes = "size_bytes"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        provider = try c.decodeIfPresent(String.self, forKey: .provider) ?? "ollama"
        isReasoningModel = try c.decodeIfPresent(Bool.self, forKey: .isReasoningModel) ?? false
        parameterSize = try c.decodeIfPresent(String.self, forKey: .parameterSize)
        quantizationLevel = try c.decodeIfPresent(String.self, forKey: .quantizationLevel)
        family = try c.decodeIfPresent(String.self, forKey: .family)
        sizeBytes = try c.decodeIfPresent(Int.self, forKey: .sizeBytes)
    }
}

/// Wrapper for the backend response: `{"models": [...]}`
struct ModelCatalogResponse: Decodable, Sendable {
    let models: [ModelInfo]
}

// MARK: - Connected agent

struct ConnectedAgent: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let name: String
    let url: String
    let description: String?
    let status: String
    let lastSeenAt: Date?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name, url, description, status
        case lastSeenAt = "last_seen_at"
        case createdAt  = "created_at"
    }

    // Hashable by ID only
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: ConnectedAgent, rhs: ConnectedAgent) -> Bool {
        lhs.id == rhs.id
    }
}

struct CreateAgentRequest: Encodable, Sendable {
    let url: String
}

// MARK: - MCP server

struct MCPServer: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let name: String
    let url: String?
    let transport: String
    let command: String?
    let status: String
    let availableTools: [MCPToolSchema]?
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id, name, url, transport, command, status
        case availableTools = "available_tools"
        case createdAt      = "created_at"
    }

    var toolCount: Int { availableTools?.count ?? 0 }
}

/// Lightweight tool schema from MCP server
struct MCPToolSchema: Codable, Hashable, Sendable {
    let name: String?
    let description: String?
}

struct MCPToolInfo: Codable, Hashable, Identifiable, Sendable {
    let name: String
    let description: String?
    let serverId: String
    let serverName: String

    var id: String { "\(serverId).\(name)" }

    enum CodingKeys: String, CodingKey {
        case name, description
        case serverId  = "server_id"
        case serverName = "server_name"
    }
}

struct CreateMCPServer: Encodable, Sendable {
    let name: String
    let url: String
    let transport: String
}
