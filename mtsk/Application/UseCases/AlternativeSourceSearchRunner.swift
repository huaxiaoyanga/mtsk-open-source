//
//  AlternativeSourceSearchRunner.swift
//  mtsk
//
//  换源候选搜索的共用执行器：阅读器 / 详情页 / 目录页各持一个，
//  统一流式进度、取消（保留已收到结果）和失败透传，不再各写一份。
//

import Foundation

@MainActor
final class AlternativeSourceSearchRunner {
    private var task: Task<[AlternativeSource], Error>?
    private var activeID: UUID?

    var isRunning: Bool { task != nil }

    /// 运行一次候选搜索。`onProgress` 在主线程回调，只在运行期间有效。
    /// 返回最终候选；被取消时抛出 `CancellationError`，调用方保留已流式收到的结果。
    func run(
        useCase: any SwitchBookSourceUseCaseProtocol,
        title: String,
        author: String?,
        currentSourceID: String,
        expectedSourceType: String?,
        forceRefresh: Bool,
        onProgress: @escaping @MainActor (CandidateSearchProgress) -> Void
    ) async throws -> [AlternativeSource] {
        cancel()
        let id = UUID()
        activeID = id
        let newTask = Task<[AlternativeSource], Error> { [weak self] in
            try await useCase.matchCandidates(
                title: title,
                author: author,
                currentSourceID: currentSourceID,
                expectedSourceType: expectedSourceType,
                forceRefresh: forceRefresh,
                onProgress: { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard self?.activeID == id else { return }
                        onProgress(progress)
                    }
                }
            )
        }
        task = newTask
        defer {
            if activeID == id { task = nil; activeID = nil }
        }
        let result = try await withTaskCancellationHandler {
            try await newTask.value
        } onCancel: {
            newTask.cancel()
        }
        try Task.checkCancellation()
        guard activeID == id else { throw CancellationError() }
        return result
    }

    func cancel() {
        task?.cancel()
        task = nil
        activeID = nil
    }
}
