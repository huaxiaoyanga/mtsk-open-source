//
//  VoicePackSchema.swift
//  mtsk
//
//  Unified schema for imported online HTTP TTS voice packs (Legado httpTTS & mtsk-voicepack)
//  and offline local model packs.
//

import CryptoKit
import Foundation

struct LegadoLoginUIField: Codable, Equatable, Identifiable, Sendable {
    var id: String { name }
    let name: String
    let type: String
    let action: String?

    init(name: String, type: String = "text", action: String? = nil) {
        self.name = name
        self.type = type
        self.action = action
    }

    var isPassword: Bool {
        type.lowercased() == "password"
    }

    var isButton: Bool {
        type.lowercased() == "button"
    }
}

/// Compatible with Android Legado `HttpTTS` entity.
struct LegadoHTTPTTSRule: Codable, Equatable, Sendable {
    var id: Int64
    var name: String
    var url: String
    var contentType: String?
    var concurrentRate: String?
    var header: String?
    var jsLib: String?
    var enabledCookieJar: Bool
    var loginUrl: String?
    var loginUi: String?
    var loginCheckJs: String?
    var lastUpdateTime: Int64

    init(
        id: Int64,
        name: String,
        url: String,
        contentType: String? = nil,
        concurrentRate: String? = "0",
        header: String? = nil,
        jsLib: String? = nil,
        enabledCookieJar: Bool = false,
        loginUrl: String? = nil,
        loginUi: String? = nil,
        loginCheckJs: String? = nil,
        lastUpdateTime: Int64 = 0
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.contentType = contentType
        self.concurrentRate = concurrentRate
        self.header = header
        self.jsLib = jsLib
        self.enabledCookieJar = enabledCookieJar
        self.loginUrl = loginUrl
        self.loginUi = loginUi
        self.loginCheckJs = loginCheckJs
        self.lastUpdateTime = lastUpdateTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let intID = try? c.decode(Int64.self, forKey: .id) {
            self.id = intID
        } else if let strID = try? c.decode(String.self, forKey: .id), let parsed = Int64(strID) {
            self.id = parsed
        } else {
            self.id = 0
        }
        self.name = try c.decode(String.self, forKey: .name)
        self.url = try c.decode(String.self, forKey: .url)
        self.contentType = try c.decodeIfPresent(String.self, forKey: .contentType)
        if let rateStr = try? c.decodeIfPresent(String.self, forKey: .concurrentRate) {
            self.concurrentRate = rateStr
        } else if let rateInt = try? c.decodeIfPresent(Int64.self, forKey: .concurrentRate) {
            self.concurrentRate = String(rateInt)
        } else {
            self.concurrentRate = nil
        }
        self.header = try c.decodeIfPresent(String.self, forKey: .header)
        self.jsLib = try c.decodeIfPresent(String.self, forKey: .jsLib)
        self.enabledCookieJar = (try? c.decodeIfPresent(Bool.self, forKey: .enabledCookieJar)) ?? false
        self.loginUrl = try c.decodeIfPresent(String.self, forKey: .loginUrl)
        self.loginUi = try c.decodeIfPresent(String.self, forKey: .loginUi)
        self.loginCheckJs = try c.decodeIfPresent(String.self, forKey: .loginCheckJs)
        self.lastUpdateTime = (try? c.decodeIfPresent(Int64.self, forKey: .lastUpdateTime)) ?? 0
    }

    /// True when the rule constructs its request URL dynamically at runtime via Legado JS or
    /// `{{...}}` templates rather than relying solely on a static literal URL.
    var usesDynamicScriptedURL: Bool {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lowered = trimmed.lowercased()
        if lowered.hasPrefix("@js:") {
            return !trimmed.dropFirst(4).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if let start = lowered.range(of: "<js>")?.upperBound,
           let end = lowered.range(of: "</js>", range: start..<lowered.endIndex)?.lowerBound {
            return !trimmed[start..<end].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if let start = trimmed.range(of: "{{")?.upperBound,
           let end = trimmed.range(of: "}}", range: start..<trimmed.endIndex)?.lowerBound {
            return !trimmed[start..<end].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return false
    }

    /// Extracts a clean URL suitable for `URL(string:)` and `CloudTTSConsentView` host display
    /// (stripping Legado `,{"method":...}` suffixes, `<js>`/`@js:` blocks, and `{{...}}` template tokens).
    func extractConsentEndpoint() -> String {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let firstHTTP = Self.firstHTTPSubstring(in: trimmed) {
            return firstHTTP
        }
        return ""
    }

    private static func firstHTTPSubstring(in raw: String) -> String? {
        var searchStart = raw.startIndex
        while searchStart < raw.endIndex,
              let httpRange = raw.range(
                  of: #"https?://[^\s,"'<>`]+"#,
                  options: .regularExpression,
                  range: searchStart..<raw.endIndex
              ) {
            if let extracted = sanitizedHTTPURL(from: String(raw[httpRange])) {
                return extracted
            }
            searchStart = httpRange.upperBound
        }
        return nil
    }

    private static func sanitizedHTTPURL(from rawCandidate: String) -> String? {
        var candidate = rawCandidate
        if let templateStart = candidate.range(of: "{{")?.lowerBound {
            candidate = String(candidate[..<templateStart])
        }
        if let braceStart = candidate.firstIndex(of: "{") {
            candidate = String(candidate[..<braceStart])
        }
        if let qIndex = candidate.firstIndex(of: "?") {
            let base = String(candidate[..<qIndex])
            let query = String(candidate[candidate.index(after: qIndex)...])
            let completePairs = query
                .split(separator: "&", omittingEmptySubsequences: true)
                .filter { !$0.hasSuffix("=") }
            candidate = completePairs.isEmpty ? base : "\(base)?\(completePairs.joined(separator: "&"))"
        }
        while candidate.hasSuffix("?") || candidate.hasSuffix("&") {
            candidate.removeLast()
        }
        if let parsed = URL(string: candidate), parsed.host?.isEmpty == false {
            return parsed.absoluteString
        }
        if let schemeRange = candidate.range(of: #"^https?://[^/?#]+"#, options: .regularExpression),
           let parsed = URL(string: String(candidate[schemeRange])),
           parsed.host?.isEmpty == false {
            return parsed.absoluteString
        }
        return nil
    }

    func parseLoginUIFields() -> [LegadoLoginUIField] {
        guard let raw = loginUi?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return array.compactMap { item in
            guard let name = (item["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty else {
                return nil
            }
            let type = (item["type"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "text"
            let action = item["action"] as? String
            return LegadoLoginUIField(name: name, type: type, action: action)
        }
    }

    var contentDigest: String {
        let components = [
            String(id),
            name,
            url,
            contentType ?? "",
            concurrentRate ?? "",
            header ?? "",
            jsLib ?? "",
            enabledCookieJar ? "1" : "0",
            loginUrl ?? "",
            loginUi ?? "",
            loginCheckJs ?? ""
        ].joined(separator: "\u{1F}")
        let hash = SHA256.hash(data: Data(components.utf8))
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}

struct TTSVoiceOption: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let name: String
    let language: String?
    let gender: String?
    let speakerID: Int?

    init(
        id: String,
        name: String,
        language: String? = nil,
        gender: String? = nil,
        speakerID: Int? = nil
    ) {
        self.id = id
        self.name = name
        self.language = language
        self.gender = gender
        self.speakerID = speakerID
    }
}

enum OfflineVoicePackEngine: String, Codable, CaseIterable, Sendable {
    case vitsPiper = "vits_piper"
    case matcha = "matcha"
    case kokoro = "kokoro"
    case sherpaAuto = "sherpa_auto"

    var displayName: String {
        switch self {
        case .vitsPiper: return String(localized: "VITS / Piper 离线模型")
        case .matcha: return String(localized: "Matcha 离线模型")
        case .kokoro: return String(localized: "Kokoro ONNX 离线模型")
        case .sherpaAuto: return String(localized: "Sherpa-ONNX 离线模型")
        }
    }
}

struct OfflineVoicePackDescriptor: Codable, Equatable, Sendable {
    var packID: String
    var directoryName: String
    var engine: OfflineVoicePackEngine
    var modelRelativePath: String
    var tokensRelativePath: String
    var lexiconRelativePath: String?
    var voicesRelativePath: String?
    var dataDirRelativePath: String?
    var dictDirRelativePath: String?
    var ruleFstsRelativePath: String?
    var vocoderRelativePath: String?
    var sampleRate: Int?
    var defaultSpeakerID: Int
    var speakerCount: Int
    var checksumSHA256: String?
    var installedBytes: Int64

    init(
        packID: String,
        directoryName: String,
        engine: OfflineVoicePackEngine,
        modelRelativePath: String,
        tokensRelativePath: String,
        lexiconRelativePath: String? = nil,
        voicesRelativePath: String? = nil,
        dataDirRelativePath: String? = nil,
        dictDirRelativePath: String? = nil,
        ruleFstsRelativePath: String? = nil,
        vocoderRelativePath: String? = nil,
        sampleRate: Int? = nil,
        defaultSpeakerID: Int = 0,
        speakerCount: Int = 1,
        checksumSHA256: String? = nil,
        installedBytes: Int64 = 0
    ) {
        self.packID = packID
        self.directoryName = directoryName
        self.engine = engine
        self.modelRelativePath = modelRelativePath
        self.tokensRelativePath = tokensRelativePath
        self.lexiconRelativePath = lexiconRelativePath
        self.voicesRelativePath = voicesRelativePath
        self.dataDirRelativePath = dataDirRelativePath
        self.dictDirRelativePath = dictDirRelativePath
        self.ruleFstsRelativePath = ruleFstsRelativePath
        self.vocoderRelativePath = vocoderRelativePath
        self.sampleRate = sampleRate
        self.defaultSpeakerID = defaultSpeakerID
        self.speakerCount = speakerCount
        self.checksumSHA256 = checksumSHA256
        self.installedBytes = installedBytes
    }

    var contentDigest: String {
        let components = [
            packID,
            directoryName,
            engine.rawValue,
            modelRelativePath,
            tokensRelativePath,
            lexiconRelativePath ?? "",
            voicesRelativePath ?? "",
            dataDirRelativePath ?? "",
            dictDirRelativePath ?? "",
            ruleFstsRelativePath ?? "",
            vocoderRelativePath ?? "",
            checksumSHA256 ?? ""
        ].joined(separator: "|")
        let hash = SHA256.hash(data: Data(components.utf8))
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}

struct TTSVoicePackConfig: Codable, Equatable, Sendable {
    enum OriginKind: String, Codable, Sendable {
        case legadoHTTPTTS
        case customProfile
        case localOfflineModel
    }

    var origin: OriginKind
    var externalID: String?
    var packageName: String?
    var lastUpdateTime: Int64
    var httpRule: LegadoHTTPTTSRule?
    var availableVoices: [TTSVoiceOption]
    var offlinePack: OfflineVoicePackDescriptor?

    init(
        origin: OriginKind,
        externalID: String? = nil,
        packageName: String? = nil,
        lastUpdateTime: Int64 = 0,
        httpRule: LegadoHTTPTTSRule? = nil,
        availableVoices: [TTSVoiceOption] = [],
        offlinePack: OfflineVoicePackDescriptor? = nil
    ) {
        self.origin = origin
        self.externalID = externalID
        self.packageName = packageName
        self.lastUpdateTime = lastUpdateTime
        self.httpRule = httpRule
        self.availableVoices = availableVoices
        self.offlinePack = offlinePack
    }

    var contentFingerprint: String {
        var parts = [origin.rawValue, externalID ?? "", packageName ?? ""]
        if let httpRule {
            parts.append(httpRule.contentDigest)
        }
        if let offlinePack {
            parts.append(offlinePack.contentDigest)
        }
        let hash = SHA256.hash(data: Data(parts.joined(separator: "#").utf8))
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - mtsk-voicepack v1 JSON Envelope

struct MTSKVoicePackEntry: Codable, Equatable, Sendable {
    var externalID: String?
    var name: String
    var kind: TTSProviderKind
    var endpoint: String
    var model: String
    var voice: String
    var synthesisOptions: TTSSynthesisOptions?
    var lastUpdateTime: Int64?
    var httpRule: LegadoHTTPTTSRule?
    var availableVoices: [TTSVoiceOption]?
}

struct MTSKVoicePackEnvelope: Codable, Equatable, Sendable {
    static let formatIdentifier = "mtsk-voicepack"
    static let currentSchemaVersion = 1

    var format: String
    var schemaVersion: Int
    var packageName: String?
    var exportedAt: Int64?
    var profiles: [MTSKVoicePackEntry]

    init(
        format: String = MTSKVoicePackEnvelope.formatIdentifier,
        schemaVersion: Int = MTSKVoicePackEnvelope.currentSchemaVersion,
        packageName: String? = nil,
        exportedAt: Int64? = nil,
        profiles: [MTSKVoicePackEntry]
    ) {
        self.format = format
        self.schemaVersion = schemaVersion
        self.packageName = packageName
        self.exportedAt = exportedAt
        self.profiles = profiles
    }
}
