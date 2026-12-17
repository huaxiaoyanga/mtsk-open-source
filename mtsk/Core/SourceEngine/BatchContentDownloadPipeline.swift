//
//  BatchContentDownloadPipeline.swift
//  mtsk
//
//  Created by Codex on 2026/10/21.
//

import Foundation

/// Pipeline coordinator for batch content downloading with single-chapter fallback.
///
/// Ported from and aligned with Android `CacheBook.kt:runBatch` and `WebBook.kt:getContentBatchAwait`.
final class BatchContentDownloadPipeline: Sendable {
    private let runner: SourceActionRunning

    init(runner: SourceActionRunning) {
        self.runner = runner
    }

    struct DownloadResult: Sendable, Equatable {
        let totalCount: Int
        let batchSavedCount: Int
        let fallbackSavedCount: Int
        let failedChapters: [ChapterItem]

        var totalSavedCount: Int {
            batchSavedCount + fallbackSavedCount
        }

        var isCompleteSuccess: Bool {
            failedChapters.isEmpty && totalSavedCount == totalCount
        }
    }

    /// Downloads a sequence of chapters.
    ///
    /// For sources supporting batch content (`source.supportContentBatch()`):
    /// - Chunks `chapters` according to `source.contentBatchSize()` (clamped 1...50).
    /// - Executes batch content download via `runner.runBatchContent`.
    /// - Any chapters missing after the batch attempt automatically fall back to single-chapter `runChapterContent`.
    ///
    /// For sources not supporting batch content:
    /// - Directly runs single-chapter `runChapterContent` on all chapters.
    func download(
        source: NormalizedBookSource,
        book: [String: String],
        chapters: [ChapterItem],
        saveContentAction: (@Sendable (ChapterItem, String, ContentSaveToken) throws -> Bool)? = nil,
        replaceRegexHandler: (@Sendable (ChapterItem, String) throws -> String)? = nil,
        onProgress: (@Sendable (Int, Int) -> Void)? = nil
    ) async throws -> DownloadResult {
        guard !chapters.isEmpty else {
            return DownloadResult(totalCount: 0, batchSavedCount: 0, fallbackSavedCount: 0, failedChapters: [])
        }

        let legadoSource = source.legadoSource
        let supportsBatch = legadoSource?.supportContentBatch() == true

        var batchSavedTotal = 0
        var fallbackSavedTotal = 0
        var failedChaptersList: [ChapterItem] = []

        if supportsBatch, let legado = legadoSource {
            let batchSize = max(1, min(50, legado.contentBatchSize()))
            let chunks = stride(from: 0, to: chapters.count, by: batchSize).map {
                Array(chapters[$0..<min($0 + batchSize, chapters.count)])
            }

            for chunk in chunks {
                try Task.checkCancellation()

                // Create ContentSaveTokens for fence coordination
                let bookUrl = (book["bookUrl"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? (book["url"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    : (book["bookUrl"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

                let tokens = Dictionary(uniqueKeysWithValues: chunk.map {
                    ($0.index, ContentSaveFence.shared.token(bookUrl: bookUrl, chapterIndex: $0.index))
                })

                let batchContext = BatchContentContext(
                    bookSource: legado,
                    book: book,
                    chapters: chunk,
                    saveTokens: tokens,
                    saveContentAction: saveContentAction,
                    replaceRegexHandler: replaceRegexHandler
                )

                let (missing, _) = try await runner.runBatchContent(
                    source: source,
                    book: book,
                    chapters: chunk,
                    batchContext: batchContext
                )

                let chunkBatchSaved = batchContext.savedCount()
                batchSavedTotal += chunkBatchSaved

                onProgress?(batchSavedTotal + fallbackSavedTotal, chapters.count)

                // Fall back any unsaved/missing chapters
                for missingChapter in missing {
                    try Task.checkCancellation()
                    let singleSuccess = await downloadSingleChapter(
                        source: source,
                        book: book,
                        chapter: missingChapter,
                        saveContentAction: saveContentAction
                    )
                    if singleSuccess {
                        fallbackSavedTotal += 1
                    } else {
                        failedChaptersList.append(missingChapter)
                    }
                    onProgress?(batchSavedTotal + fallbackSavedTotal, chapters.count)
                }
            }
        } else {
            // Direct single chapter download
            for chapter in chapters {
                try Task.checkCancellation()
                let singleSuccess = await downloadSingleChapter(
                    source: source,
                    book: book,
                    chapter: chapter,
                    saveContentAction: saveContentAction
                )
                if singleSuccess {
                    fallbackSavedTotal += 1
                } else {
                    failedChaptersList.append(chapter)
                }
                onProgress?(fallbackSavedTotal, chapters.count)
            }
        }

        return DownloadResult(
            totalCount: chapters.count,
            batchSavedCount: batchSavedTotal,
            fallbackSavedCount: fallbackSavedTotal,
            failedChapters: failedChaptersList
        )
    }

    private func downloadSingleChapter(
        source: NormalizedBookSource,
        book: [String: String],
        chapter: ChapterItem,
        saveContentAction: (@Sendable (ChapterItem, String, ContentSaveToken) throws -> Bool)?
    ) async -> Bool {
        do {
            let bookUrl = (book["bookUrl"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? (book["url"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                : (book["bookUrl"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let token = ContentSaveFence.shared.token(bookUrl: bookUrl, chapterIndex: chapter.index)

            let (contentModel, _) = try await runner.runChapterContent(
                source: source,
                inputURL: chapter.url,
                maxPageCount: 30,
                nextChapterURL: nil,
                chapterTitle: chapter.title,
                book: book,
                chapterVariables: chapter.ruleVariables
            )

            let text = contentModel.cleanContent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? contentModel.rawContent
                : contentModel.cleanContent

            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return false
            }

            if let saveContentAction {
                return try saveContentAction(chapter, text, token)
            } else {
                return ContentSaveFence.shared.writeIfCurrent(key: token.key, expectedVersion: token.version) {
                    // No-op version update when no custom save action is provided
                }
            }
        } catch {
            return false
        }
    }
}
