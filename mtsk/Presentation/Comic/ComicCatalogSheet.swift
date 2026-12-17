//
//  ComicCatalogSheet.swift
//  mtsk
//
//  漫画目录：复用文字阅读器同款 CatalogPageView（全屏左滑 Report，与 sheet 形态统一）。
//

import SwiftUI

/// 漫画目录面板（present/dismiss 由调用方经 AppMotion 动画，与文字目录同转场）。
struct ComicCatalogPanel: View {
    let chapters: [ComicChapterDescriptor]
    let sourceID: String
    let bookURL: String?
    let bookTitle: String
    let currentChapterIndex: Int
    let onSelectChapter: (Int) -> Void
    var onRequestSourceSwitch: (() -> Void)? = nil
    var onClose: (() -> Void)? = nil

    @State private var isReversed = false
    @State private var selectedSegment = 0
    @State private var searchText = ""

    var body: some View {
        CatalogPageView(
            bookTitle: bookTitle,
            chapters: chapterItems,
            currentChapterID: currentChapterID,
            cachedChapterIDs: [],
            bookmarks: [],
            showsBookmarks: false,
            isLoading: false,
            errorMessage: nil,
            continuationTitle: nil,
            isReversed: $isReversed,
            selectedSegment: $selectedSegment,
            searchText: $searchText,
            onClose: { onClose?() },
            onSelectChapter: { item in onSelectChapter(item.index) },
            onSelectBookmark: { _ in },
            onRefresh: nil,
            onSwitchSource: onRequestSourceSwitch
        )
    }

    private var chapterItems: [ChapterItem] {
        chapters.map {
            ChapterItem(
                sourceID: sourceID,
                title: $0.title,
                url: $0.url,
                baseUrl: $0.tocURL,
                detailUrl: $0.tocURL,
                bookUrl: $0.bookURL ?? bookURL,
                index: $0.index,
                ruleVariables: $0.ruleVariables
            )
        }
    }

    private var currentChapterID: String? {
        guard let current = chapters.first(where: { $0.index == currentChapterIndex }) else { return nil }
        return "\(sourceID)::\(current.bookURL ?? bookURL ?? "")::\(current.url)"
    }
}
