//
//  DirectLinkUploadService.swift
//  mtsk
//
//  Created by Codex on 2026/5/8.
//

import Foundation

/// 文件上传服务（对标 Android DirectLinkUpload / AnalyzeUrl.upload 的 fileRequest 注入链路）。
///
/// 这里保持职责收敛：
/// - 注册 fileRequest 对应文件到 FileUploadRegistry
/// - 使用 LegadoRequestBuilder 构建 RequestDescriptor
/// - 使用 ResponseLoader 执行请求
/// - 无论成功失败都清理本次注册字段，避免串请求
final class DirectLinkUploadService: Sendable {
    static let shared = DirectLinkUploadService()

    private init() {}

    func upload(
        ruleURL: String?,
        field fieldName: String,
        fileName: String,
        fileData: Data,
        contentType: String? = nil,
        context: LegadoActionContext,
        builder: LegadoRequestBuilder,
        responseLoader: ResponseLoader
    ) async throws -> LoadedResponse {
        FileUploadRegistry.shared.register(
            field: fieldName,
            data: fileData,
            fileName: fileName,
            contentType: contentType
        )
        defer { FileUploadRegistry.shared.unregister(fieldName) }

        let descriptor = try builder.build(ruleURL: ruleURL, context: context)
        return try await responseLoader.load(descriptor)
    }

    func batchUpload(
        ruleURL: String?,
        files: [(fieldName: String, fileName: String, data: Data, contentType: String?)],
        context: LegadoActionContext,
        builder: LegadoRequestBuilder,
        responseLoader: ResponseLoader
    ) async throws -> LoadedResponse {
        let registeredFields = files.map(\.fieldName)
        for file in files {
            FileUploadRegistry.shared.register(
                field: file.fieldName,
                data: file.data,
                fileName: file.fileName,
                contentType: file.contentType
            )
        }
        defer {
            for field in registeredFields {
                FileUploadRegistry.shared.unregister(field)
            }
        }

        let descriptor = try builder.build(ruleURL: ruleURL, context: context)
        return try await responseLoader.load(descriptor)
    }
}
