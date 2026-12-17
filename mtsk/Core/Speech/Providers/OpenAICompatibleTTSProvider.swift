//
//  OpenAICompatibleTTSProvider.swift
//  mtsk
//
//  Created by Antigravity on 2026/9/18.
//

import Foundation

final class OpenAICompatibleTTSProvider: TTSProvider, Sendable {
    let id: String
    let displayName: String
    let kind: TTSProviderKind = .openAICompatible
    let capabilities: TTSProviderCapabilities
    let credentialSchema: [TTSCredentialDescriptor]

    let baseURL: String
    let defaultModel: String
    let apiKeyProvider: @Sendable () -> String
    private let urlSession: URLSession

    init(
        id: String = "openai-tts",
        displayName: String = "OpenAI 兼容协议",
        baseURL: String = "https://api.openai.com/v1",
        defaultModel: String = "tts-1",
        apiKeyProvider: @escaping @Sendable () -> String,
        urlSession: URLSession = .shared
    ) {
        self.id = id
        self.displayName = displayName
        self.baseURL = baseURL
        self.defaultModel = defaultModel
        self.apiKeyProvider = apiKeyProvider
        self.urlSession = urlSession
        self.credentialSchema = TTSProviderKind.openAICompatible.defaultCredentialSchema
        self.capabilities = TTSProviderCapabilities(
            supportsStreaming: false,
            supportsVoiceList: true,
            supportsVoiceClone: false,
            supportsSSML: false,
            supportsEmotion: false,
            supportsPitch: false,
            supportsTimestamps: false,
            maxInputLength: 4096
        )
    }

    convenience init(
        profile: TTSProviderProfile,
        secureStore: any SecureCredentialStoring = KeychainCredentialStore.shared,
        urlSession: URLSession = .shared
    ) {
        self.init(
            id: profile.id.uuidString,
            displayName: profile.name,
            baseURL: profile.endpoint.isEmpty ? "https://api.openai.com/v1" : profile.endpoint,
            defaultModel: profile.model,
            apiKeyProvider: { [profile] in
                profile.loadCredential("apiKey", from: secureStore)
            },
            urlSession: urlSession
        )
    }

    static func resolveEndpointURL(from baseURL: String) -> URL? {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if trimmed.hasSuffix("/audio/speech") || trimmed.hasSuffix("/audio/speech/") {
            return URL(string: trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        }

        let cleanBase = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if cleanBase.hasSuffix("/v1") {
            return URL(string: "\(cleanBase)/audio/speech")
        }
        return URL(string: "\(cleanBase)/v1/audio/speech")
    }

    func synthesize(_ request: TTSSynthesisRequest) async throws -> TTSSynthesisOutput {
        let trimmed = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw TTSServiceError.emptyAudioData
        }

        let apiKey = apiKeyProvider().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            throw TTSServiceError.unconfigured("未填写 API Key")
        }

        guard let endpointURL = Self.resolveEndpointURL(from: baseURL) else {
            throw TTSServiceError.invalidURL(baseURL)
        }

        var urlRequest = URLRequest(url: endpointURL)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.timeoutInterval = 30

        let selectedModel = defaultModel.isEmpty ? "tts-1" : defaultModel
        let selectedVoice = (request.voice?.isEmpty ?? true) ? "alloy" : request.voice!

        let payload: [String: Any] = [
            "model": selectedModel,
            "input": trimmed,
            "voice": selectedVoice,
            "response_format": request.format.rawValue,
            "speed": min(max(request.speed, 0.25), 4.0)
        ]

        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])

        let (data, response) = try await urlSession.data(for: urlRequest)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw TTSServiceError.networkFailure("无效的 HTTP 响应")
        }

        switch httpResponse.statusCode {
        case 200...299:
            guard !data.isEmpty else {
                throw TTSServiceError.emptyAudioData
            }
            return .audio(TTSAudioArtifact(audioData: data, format: request.format))
        case 401:
            let msg = String(data: data, encoding: .utf8) ?? "API Key 鉴权失败"
            throw TTSServiceError.unauthorized(msg)
        case 429:
            let msg = String(data: data, encoding: .utf8) ?? "请求超限，触发频率限制(429)"
            throw TTSServiceError.rateLimited(msg)
        default:
            let msg = String(data: data, encoding: .utf8) ?? "HTTP 状态码 \(httpResponse.statusCode)"
            throw TTSServiceError.serverError(statusCode: httpResponse.statusCode, message: msg)
        }
    }

    func testConnection() async throws {
        _ = try await synthesize(
            TTSSynthesisRequest(text: "测试", profileID: UUID())
        )
    }

    func voices() async throws -> [TTSVoice] {
        [
            TTSVoice(id: "alloy", name: "Alloy (中性平衡)", language: "通用", gender: "中性"),
            TTSVoice(id: "echo", name: "Echo (沉稳男声)", language: "通用", gender: "男"),
            TTSVoice(id: "fable", name: "Fable (富有表现力)", language: "通用", gender: "男"),
            TTSVoice(id: "onyx", name: "Onyx (低沉男声)", language: "通用", gender: "男"),
            TTSVoice(id: "nova", name: "Nova (活力女声)", language: "通用", gender: "女"),
            TTSVoice(id: "shimmer", name: "Shimmer (清晰清脆女声)", language: "通用", gender: "女")
        ]
    }
}
