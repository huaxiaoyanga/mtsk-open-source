import Foundation

/// Stable boundaries for the source-first execution pipeline.
///
/// The order is intentional and mirrors the Android source lifecycle while
/// keeping transport and parser details replaceable on iOS.
enum SourcePipelineStage: String, Codable, CaseIterable, Hashable, Sendable {
    case request
    case load
    case decode
    case select
    case map
    case postprocess
    case validate
}

enum SourceDocumentFormat: String, Codable, Hashable, Sendable {
    case text
    case html
    case json
    case xml
    case binary
}

enum SourcePipelineError: Error, LocalizedError, Hashable, Sendable {
    case invalidStageOrder(expected: [SourcePipelineStage], actual: [SourcePipelineStage])
    case missingInput(stage: SourcePipelineStage, field: String)
    case unsuccessfulResponse(statusCode: Int?)
    case emptyOutput(stage: SourcePipelineStage)

    var errorDescription: String? {
        switch self {
        case let .invalidStageOrder(expected, actual):
            return "书源流水线阶段顺序无效：expected=\(expected.map(\.rawValue).joined(separator: ",")), actual=\(actual.map(\.rawValue).joined(separator: ","))"
        case let .missingInput(stage, field):
            return "书源流水线 \(stage.rawValue) 阶段缺少 \(field)"
        case let .unsuccessfulResponse(statusCode):
            return "书源响应状态失败：\(statusCode.map(String.init) ?? "unknown")"
        case let .emptyOutput(stage):
            return "书源流水线 \(stage.rawValue) 阶段输出为空"
        }
    }
}

struct SourcePipelineDocument: Codable, Hashable, Sendable {
    let rawData: Data
    let text: String
    let format: SourceDocumentFormat
    let responseURL: String
    let headers: [String: String]

    init(response: SourceResponseContext) {
        self.rawData = response.rawData
        self.text = response.text
            ?? LoadedResponse.decodeText(from: response.rawData, headers: response.headers)
            ?? ""
        self.format = Self.inferFormat(headers: response.headers, text: text)
        self.responseURL = response.responseURL
        self.headers = response.headers
    }

    private static func inferFormat(headers: [String: String], text: String) -> SourceDocumentFormat {
        let contentType = headers.first { key, _ in
            key.caseInsensitiveCompare("Content-Type") == .orderedSame
        }?.value.lowercased() ?? ""
        if contentType.contains("json") || text.trimmingCharacters(in: .whitespacesAndNewlines).first == "{" {
            return .json
        }
        if contentType.contains("xml") || text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<?xml") {
            return .xml
        }
        if contentType.contains("html") || text.range(of: #"(?is)<(?:!doctype\s+html|html\b|body\b)"#, options: .regularExpression) != nil {
            return .html
        }
        if text.isEmpty {
            return .binary
        }
        return .text
    }
}

struct SourcePipelineNode: Codable, Hashable, Sendable {
    let value: String
    let baseURL: String
    let responseURL: String
    let index: Int
}

struct SourcePipelineState: Hashable, Sendable {
    let context: SourceExecutionContext
    let request: RequestDescriptor?
    let response: SourceResponseContext?
    let document: SourcePipelineDocument?
    let nodes: [SourcePipelineNode]
    let records: [[String: String]]
    let outputText: String?
    let warnings: [String]
    let completedStages: [SourcePipelineStage]

    init(context: SourceExecutionContext) {
        self.context = context
        self.request = nil
        self.response = nil
        self.document = nil
        self.nodes = []
        self.records = []
        self.outputText = nil
        self.warnings = []
        self.completedStages = []
    }

    func replacing(request: RequestDescriptor?) -> Self {
        Self(
            context: context,
            request: request,
            response: response,
            document: document,
            nodes: nodes,
            records: records,
            outputText: outputText,
            warnings: warnings,
            completedStages: completedStages
        )
    }

    func replacing(response: SourceResponseContext?) -> Self {
        Self(
            context: context,
            request: request,
            response: response,
            document: document,
            nodes: nodes,
            records: records,
            outputText: outputText,
            warnings: warnings,
            completedStages: completedStages
        )
    }

    func replacing(document: SourcePipelineDocument?) -> Self {
        Self(
            context: context,
            request: request,
            response: response,
            document: document,
            nodes: nodes,
            records: records,
            outputText: outputText,
            warnings: warnings,
            completedStages: completedStages
        )
    }

    func replacing(nodes: [SourcePipelineNode]) -> Self {
        Self(
            context: context,
            request: request,
            response: response,
            document: document,
            nodes: nodes,
            records: records,
            outputText: outputText,
            warnings: warnings,
            completedStages: completedStages
        )
    }

    func replacing(records: [[String: String]]) -> Self {
        Self(
            context: context,
            request: request,
            response: response,
            document: document,
            nodes: nodes,
            records: records,
            outputText: outputText,
            warnings: warnings,
            completedStages: completedStages
        )
    }

    func replacing(outputText: String?) -> Self {
        Self(
            context: context,
            request: request,
            response: response,
            document: document,
            nodes: nodes,
            records: records,
            outputText: outputText,
            warnings: warnings,
            completedStages: completedStages
        )
    }

    fileprivate func markingCompleted(_ stage: SourcePipelineStage) -> Self {
        Self(
            context: context,
            request: request,
            response: response,
            document: document,
            nodes: nodes,
            records: records,
            outputText: outputText,
            warnings: warnings,
            completedStages: completedStages + [stage]
        )
    }

    private init(
        context: SourceExecutionContext,
        request: RequestDescriptor?,
        response: SourceResponseContext?,
        document: SourcePipelineDocument?,
        nodes: [SourcePipelineNode],
        records: [[String: String]],
        outputText: String?,
        warnings: [String],
        completedStages: [SourcePipelineStage]
    ) {
        self.context = context
        self.request = request
        self.response = response
        self.document = document
        self.nodes = nodes
        self.records = records
        self.outputText = outputText
        self.warnings = warnings
        self.completedStages = completedStages
    }
}

protocol SourcePipelineStageExecutor {
    var stage: SourcePipelineStage { get }
    func execute(_ state: SourcePipelineState) async throws -> SourcePipelineState
}

struct SourceClosureStage: SourcePipelineStageExecutor {
    let stage: SourcePipelineStage
    private let operation: (SourcePipelineState) async throws -> SourcePipelineState

    init(
        stage: SourcePipelineStage,
        operation: @escaping (SourcePipelineState) async throws -> SourcePipelineState
    ) {
        self.stage = stage
        self.operation = operation
    }

    func execute(_ state: SourcePipelineState) async throws -> SourcePipelineState {
        try await operation(state)
    }
}

struct SourcePipeline {
    private let stages: [SourcePipelineStageExecutor]

    init(stages: [SourcePipelineStageExecutor]) {
        self.stages = stages
    }

    func run(context: SourceExecutionContext) async throws -> SourcePipelineState {
        let actual = stages.map(\.stage)
        let expected = SourcePipelineStage.allCases
        guard actual == expected else {
            throw SourcePipelineError.invalidStageOrder(expected: expected, actual: actual)
        }

        var state = SourcePipelineState(context: context)
        for stage in stages {
            state = try await stage.execute(state).markingCompleted(stage.stage)
        }
        return state
    }
}

/// Minimal decode stage used by the adapter and contract tests. Rule-aware
/// selection remains replaceable; this stage only turns transport bytes into
/// a document with stable URL, header and charset semantics.
struct SourceTextDecodeStage: SourcePipelineStageExecutor {
    let stage = SourcePipelineStage.decode

    func execute(_ state: SourcePipelineState) async throws -> SourcePipelineState {
        guard let response = state.response else {
            throw SourcePipelineError.missingInput(stage: stage, field: "response")
        }
        return state.replacing(document: SourcePipelineDocument(response: response))
    }
}

/// Identity selector: preserves the complete document as one node. A Legado
/// CSS/JSONPath/XPath selector can replace this stage without changing the
/// transport or downstream contracts.
struct SourceIdentitySelectStage: SourcePipelineStageExecutor {
    let stage = SourcePipelineStage.select

    func execute(_ state: SourcePipelineState) async throws -> SourcePipelineState {
        guard let document = state.document else {
            throw SourcePipelineError.missingInput(stage: stage, field: "document")
        }
        let node = SourcePipelineNode(
            value: document.text,
            baseURL: document.responseURL,
            responseURL: document.responseURL,
            index: 0
        )
        return state.replacing(nodes: document.text.isEmpty ? [] : [node])
    }
}

struct SourceRecordMapStage: SourcePipelineStageExecutor {
    let stage = SourcePipelineStage.map

    func execute(_ state: SourcePipelineState) async throws -> SourcePipelineState {
        let records = state.nodes.map { node in
            ["value": node.value, "index": String(node.index)]
        }
        return state.replacing(records: records)
    }
}

struct SourceTextPostProcessStage: SourcePipelineStageExecutor {
    let stage = SourcePipelineStage.postprocess

    func execute(_ state: SourcePipelineState) async throws -> SourcePipelineState {
        let output = state.records
            .compactMap { $0["value"] }
            .joined(separator: "\n")
        return state.replacing(outputText: output)
    }
}

struct SourceOutputValidationStage: SourcePipelineStageExecutor {
    let stage = SourcePipelineStage.validate

    func execute(_ state: SourcePipelineState) async throws -> SourcePipelineState {
        guard let response = state.response else {
            throw SourcePipelineError.missingInput(stage: stage, field: "response")
        }
        guard response.isSuccessful else {
            throw SourcePipelineError.unsuccessfulResponse(statusCode: response.statusCode)
        }
        guard let output = state.outputText?.trimmingCharacters(in: .whitespacesAndNewlines), !output.isEmpty else {
            throw SourcePipelineError.emptyOutput(stage: stage)
        }
        return state.replacing(outputText: output)
    }
}

/// Compatibility seam for the existing LegadoSourceActionRunner. The runner
/// still owns the source-specific orchestration, but all new code can consume
/// the same immutable context and response boundary without importing the
/// runner's private helpers.
enum LegacySourcePipelineAdapter {
    static func executionContext(
        sourceID: String,
        source: LegadoBookSource,
        actionID: String,
        key: String?,
        page: Int,
        baseURL: String?,
        responseURL: String?,
        book: [String: String],
        chapter: [String: String],
        filters: [String: String],
        extras: [String: Any]
    ) -> SourceExecutionContext {
        SourceExecutionContext(
            sourceID: sourceID,
            source: source,
            actionID: actionID,
            key: key,
            page: page,
            baseURL: baseURL,
            responseURL: responseURL,
            book: book,
            chapter: chapter,
            filters: filters,
            extras: extras.reduce(into: [String: String]()) { result, pair in
                let value = String(describing: pair.value).trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty {
                    result[pair.key] = value
                }
            }
        )
    }

    static func responseContext(
        request: RequestDescriptor,
        response: LoadedResponse
    ) -> SourceResponseContext {
        SourceResponseContext(
            requestURL: request.url,
            baseURL: request.url,
            response: response
        )
    }
}
