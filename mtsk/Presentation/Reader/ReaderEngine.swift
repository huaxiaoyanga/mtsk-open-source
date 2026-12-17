//
//  ReaderEngine.swift
//  mtsk
//
//  Created by Codex on 2026/5/3.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

protocol ReaderEngine {
    func paginate(request: ReaderPaginationRequest) -> ReaderPaginationResult
    func paginateStream(
        request: ReaderPaginationRequest,
        options: ReaderPaginationStreamOptions
    ) -> AsyncStream<ReaderPaginationBatch>
}

struct ReaderPaginationRequest: Sendable {
    let text: String
    let attributedText: ReaderAttributedText?
    let size: CGSize
    let fontName: String
    let fontSize: CGFloat
    let lineSpacing: CGFloat
    let alignment: NSTextAlignment
    let typography: ReaderTypographySettings
    let firstPageReservedHeight: CGFloat
    let continuingPageReservedHeight: CGFloat

    init(
        text: String,
        attributedText: ReaderAttributedText? = nil,
        size: CGSize,
        fontName: String,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        alignment: NSTextAlignment,
        typography: ReaderTypographySettings = .standardReader,
        firstPageReservedHeight: CGFloat,
        continuingPageReservedHeight: CGFloat = 0
    ) {
        self.text = text
        self.attributedText = attributedText
        self.size = size
        self.fontName = fontName
        self.fontSize = fontSize
        self.lineSpacing = lineSpacing
        self.alignment = alignment
        self.typography = typography
        self.firstPageReservedHeight = firstPageReservedHeight
        self.continuingPageReservedHeight = continuingPageReservedHeight
    }
}

struct ReaderPaginationResult: Sendable {
    let pageRanges: [ReaderPageRange]

    var totalPages: Int {
        pageRanges.count
    }
}

struct ReaderPaginationBatch: Sendable {
    let pageRanges: [ReaderPageRange]
    let isComplete: Bool
}

struct ReaderPaginationStreamOptions: Sendable {
    let firstBatchPageCount: Int
    let batchPageCount: Int

    static let `default` = ReaderPaginationStreamOptions(
        firstBatchPageCount: 1,
        batchPageCount: 8
    )

    var resolvedFirstBatchPageCount: Int {
        max(firstBatchPageCount, 1)
    }

    var resolvedBatchPageCount: Int {
        max(batchPageCount, 1)
    }
}

struct SwiftUITextReaderEngine: ReaderEngine {
    static let shared = SwiftUITextReaderEngine()

    func paginate(request: ReaderPaginationRequest) -> ReaderPaginationResult {
        ReaderPaginationResult(
            pageRanges: ReaderTextPaginator.paginate(
                text: request.text,
                attributedText: request.attributedText,
                size: request.size,
                fontName: request.fontName,
                fontSize: request.fontSize,
                lineSpacing: request.lineSpacing,
                alignment: request.alignment,
                typography: request.typography,
                firstPageReservedHeight: request.firstPageReservedHeight,
                continuingPageReservedHeight: request.continuingPageReservedHeight
            )
        )
    }

    func paginateStream(
        request: ReaderPaginationRequest,
        options: ReaderPaginationStreamOptions = .default
    ) -> AsyncStream<ReaderPaginationBatch> {
        AsyncStream(bufferingPolicy: .bufferingNewest(2)) { continuation in
            let task = Task.detached(priority: .userInitiated) {
                ReaderTextPaginator.paginateStreaming(
                    text: request.text,
                    attributedText: request.attributedText,
                    size: request.size,
                    fontName: request.fontName,
                    fontSize: request.fontSize,
                    lineSpacing: request.lineSpacing,
                    alignment: request.alignment,
                    typography: request.typography,
                    firstPageReservedHeight: request.firstPageReservedHeight,
                    continuingPageReservedHeight: request.continuingPageReservedHeight,
                    options: options
                ) { batch in
                    guard !Task.isCancelled else { return false }
                    continuation.yield(batch)
                    return true
                }
                continuation.finish()
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }
}

private enum ReaderTextPaginator {
#if canImport(UIKit)
    static func paginate(
        text: String,
        attributedText: ReaderAttributedText?,
        size: CGSize,
        fontName: String,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        alignment: NSTextAlignment,
        typography: ReaderTypographySettings,
        firstPageReservedHeight: CGFloat,
        continuingPageReservedHeight: CGFloat
    ) -> [ReaderPageRange] {
        paginateByMeasuredLayout(
            text: text,
            attributedText: attributedText,
            size: size,
            fontName: fontName,
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            alignment: alignment,
            typography: typography,
            firstPageReservedHeight: firstPageReservedHeight,
            continuingPageReservedHeight: continuingPageReservedHeight
        )
    }

    static func paginateStreaming(
        text: String,
        attributedText: ReaderAttributedText?,
        size: CGSize,
        fontName: String,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        alignment: NSTextAlignment,
        typography: ReaderTypographySettings,
        firstPageReservedHeight: CGFloat,
        continuingPageReservedHeight: CGFloat,
        options: ReaderPaginationStreamOptions,
        onBatch: @escaping @Sendable (ReaderPaginationBatch) -> Bool
    ) {
        _ = paginateByMeasuredLayout(
            text: text,
            attributedText: attributedText,
            size: size,
            fontName: fontName,
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            alignment: alignment,
            typography: typography,
            firstPageReservedHeight: firstPageReservedHeight,
            continuingPageReservedHeight: continuingPageReservedHeight,
            streamOptions: options,
            onBatch: onBatch
        )
    }

    private static func paginateByMeasuredLayout(
        text: String,
        attributedText: ReaderAttributedText?,
        size: CGSize,
        fontName: String,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        alignment: NSTextAlignment,
        typography: ReaderTypographySettings,
        firstPageReservedHeight: CGFloat,
        continuingPageReservedHeight: CGFloat,
        streamOptions: ReaderPaginationStreamOptions? = nil,
        onBatch: (@Sendable (ReaderPaginationBatch) -> Bool)? = nil
    ) -> [ReaderPageRange] {
        let content = text as NSString
        let contentBounds = readableContentRange(in: content)
        guard contentBounds.length > 0 else {
            emitFinalStreamingBatch([.empty], options: streamOptions, onBatch: onBatch)
            return [.empty]
        }
        let contentEnd = contentBounds.location + contentBounds.length

        let frame = CGSize(
            width: max(size.width, 80),
            height: max(size.height, 120)
        )
        var pageRanges: [ReaderPageRange] = []
        var pageIndex = 0
        var pageStartCharacterIndex = contentBounds.location
        var lastStreamedPageCount = 0
        var shouldContinue = true

        let displayAttributedText = ReaderAttributedTextFormatter.makeDisplayAttributedString(
            text: text,
            attributedText: attributedText,
            fontName: fontName,
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            alignment: alignment,
            typography: typography
        )

        func availableHeight(for pageIndex: Int) -> CGFloat {
            let reservedHeight = pageIndex == 0 ? firstPageReservedHeight : continuingPageReservedHeight
            return max(frame.height - reservedHeight, 96)
        }

        func fallbackLineEnd(from location: Int) -> Int {
            guard location < contentEnd else { return contentEnd }
            var lineStart = 0
            var lineEnd = 0
            var contentsEnd = 0
            content.getLineStart(
                &lineStart,
                end: &lineEnd,
                contentsEnd: &contentsEnd,
                for: NSRange(location: location, length: 0)
            )
            return min(max(lineEnd, location + 1), contentEnd)
        }

        func appendPage(upTo end: Int) {
            let resolvedEnd = min(max(end, pageStartCharacterIndex + 1), contentEnd)
            let range = ReaderPageRange(
                location: pageStartCharacterIndex,
                length: max(resolvedEnd - pageStartCharacterIndex, 1)
            )
            pageRanges.append(range)

            pageStartCharacterIndex = range.endLocation
            while pageStartCharacterIndex < contentEnd {
                let scalar = content.character(at: pageStartCharacterIndex)
                if scalar == 10 || scalar == 13 {
                    pageStartCharacterIndex += 1
                } else {
                    break
                }
            }
            pageIndex += 1

            if let streamOptions,
               shouldEmitStreamingBatch(
                    pageCount: pageRanges.count,
                    lastEmittedPageCount: lastStreamedPageCount,
                    options: streamOptions
               ),
               let onBatch {
                guard onBatch(ReaderPaginationBatch(pageRanges: pageRanges, isComplete: false)) else {
                    shouldContinue = false
                    return
                }
                lastStreamedPageCount = pageRanges.count
            }
        }

        while pageStartCharacterIndex < contentEnd, shouldContinue {
            guard !Task.isCancelled else {
                shouldContinue = false
                break
            }

            let layoutRange = NSRange(
                location: pageStartCharacterIndex,
                length: contentEnd - pageStartCharacterIndex
            )
            let layoutRect = CGRect(
                x: 0,
                y: 0,
                width: frame.width,
                height: availableHeight(for: pageIndex)
            )
            let visibleRange = ReaderDTCoreTextLayout.visibleRange(
                in: displayAttributedText,
                rect: layoutRect,
                range: layoutRange
            )
            let visibleEnd = min(NSMaxRange(visibleRange), contentEnd)
            let fallbackEnd = fallbackLineEnd(from: pageStartCharacterIndex)
            let pageEnd = visibleEnd > pageStartCharacterIndex
                ? visibleEnd
                : fallbackEnd
            appendPage(upTo: pageEnd)
        }

        guard shouldContinue else {
            return pageRanges.isEmpty ? [contentBounds.readerPageRange] : pageRanges
        }
        if pageStartCharacterIndex < contentEnd {
            appendPage(upTo: contentEnd)
        }

        let resolved = pageRanges.isEmpty ? [contentBounds.readerPageRange] : pageRanges
        emitFinalStreamingBatch(resolved, options: streamOptions, onBatch: onBatch)
        return resolved
    }
#else
    static func paginate(
        text: String,
        attributedText: ReaderAttributedText?,
        size: CGSize,
        fontName: String,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        alignment: NSTextAlignment,
        typography: ReaderTypographySettings,
        firstPageReservedHeight: CGFloat,
        continuingPageReservedHeight: CGFloat
    ) -> [ReaderPageRange] {
        let charsPerPage = 900
        let content = text as NSString
        let bounds = readableContentRange(in: content)
        guard bounds.length > 0 else { return [.empty] }
        if bounds.length <= charsPerPage {
            return [bounds.readerPageRange]
        }
        var pageRanges: [ReaderPageRange] = []
        var start = bounds.location
        let end = bounds.location + bounds.length
        while start < end {
            let nextEnd = min(start + charsPerPage, end)
            pageRanges.append(ReaderPageRange(location: start, length: nextEnd - start))
            start = nextEnd
        }
        return pageRanges
    }

    static func paginateStreaming(
        text: String,
        attributedText: ReaderAttributedText?,
        size: CGSize,
        fontName: String,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        alignment: NSTextAlignment,
        typography: ReaderTypographySettings,
        firstPageReservedHeight: CGFloat,
        continuingPageReservedHeight: CGFloat,
        options: ReaderPaginationStreamOptions,
        onBatch: @escaping @Sendable (ReaderPaginationBatch) -> Bool
    ) {
        let pageRanges = paginate(
            text: text,
            attributedText: attributedText,
            size: size,
            fontName: fontName,
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            alignment: alignment,
            typography: typography,
            firstPageReservedHeight: firstPageReservedHeight,
            continuingPageReservedHeight: continuingPageReservedHeight
        )
        guard pageRanges.count > options.resolvedFirstBatchPageCount else {
            _ = onBatch(ReaderPaginationBatch(pageRanges: pageRanges, isComplete: true))
            return
        }
        let firstBatch = Array(pageRanges.prefix(options.resolvedFirstBatchPageCount))
        guard onBatch(ReaderPaginationBatch(pageRanges: firstBatch, isComplete: false)) else { return }
        _ = onBatch(ReaderPaginationBatch(pageRanges: pageRanges, isComplete: true))
    }
#endif

    private static func shouldEmitStreamingBatch(
        pageCount: Int,
        lastEmittedPageCount: Int,
        options: ReaderPaginationStreamOptions
    ) -> Bool {
        guard pageCount > lastEmittedPageCount else { return false }
        if lastEmittedPageCount == 0 {
            return pageCount >= options.resolvedFirstBatchPageCount
        }
        return pageCount - lastEmittedPageCount >= options.resolvedBatchPageCount
    }

    private static func emitFinalStreamingBatch(
        _ pageRanges: [ReaderPageRange],
        options: ReaderPaginationStreamOptions?,
        onBatch: (@Sendable (ReaderPaginationBatch) -> Bool)?
    ) {
        guard options != nil, let onBatch else { return }
        _ = onBatch(ReaderPaginationBatch(pageRanges: pageRanges, isComplete: true))
    }

    private static func readableContentRange(in content: NSString) -> NSRange {
        let length = content.length
        guard length > 0 else { return NSRange(location: 0, length: 0) }
        var start = 0
        var end = length
        while start < end, isTrimmedWhitespace(content.character(at: start)) {
            start += 1
        }
        while end > start, isTrimmedWhitespace(content.character(at: end - 1)) {
            end -= 1
        }
        return NSRange(location: start, length: max(end - start, 0))
    }

    private static func isTrimmedWhitespace(_ value: unichar) -> Bool {
        guard let scalar = UnicodeScalar(Int(value)) else { return false }
        return CharacterSet.whitespacesAndNewlines.contains(scalar)
    }
}

private extension NSRange {
    var readerPageRange: ReaderPageRange {
        ReaderPageRange(location: location, length: length)
    }
}
