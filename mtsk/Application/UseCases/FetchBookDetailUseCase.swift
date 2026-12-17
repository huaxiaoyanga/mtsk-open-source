//
//  FetchBookDetailUseCase.swift
//  mtsk
//
//  Created by Codex on 2026/3/19.
//

import Foundation

struct FetchBookDetailUseCase {
    private let sourceRepository: SourceRepositoryProtocol
    private let runner: SourceActionRunning

    init(sourceRepository: SourceRepositoryProtocol, runner: SourceActionRunning) {
        self.sourceRepository = sourceRepository
        self.runner = runner
    }

    @MainActor
    func execute(
        sourceID: String,
        detailURL: String,
        book: [String: String] = [:]
    ) async throws -> (BookDetailModel, SourceRunReport) {
        guard let source = try await sourceRepository.resolveBookSource(alias: sourceID) else {
            throw ReaderError.sourceNotFound(sourceID)
        }
        return try await runner.runBookDetail(source: source.normalized, inputURL: detailURL, book: book)
    }
}
