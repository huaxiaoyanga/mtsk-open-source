import SwiftUI

/// 「推荐书籍」页：全部计算在本机完成，不联网、不上传阅读记录。
/// 用户首次明示授权后启用端侧内容画像；未授权 / 无画像时自动降级为当前书源热门榜单。
struct RecommendedBooksView: View {
    @EnvironmentObject private var container: DependencyContainer
    @Environment(\.colorScheme) private var colorScheme

    @ObservedObject var discoverViewModel: DiscoverViewModel
    let onSelectBook: (SearchBookItem) -> Void

    @StateObject private var historyViewModel: ReadingHistoryViewModel
    @State private var enabled = BookRecommendationPreference.isEnabled
    @State private var hasSeenConsent = BookRecommendationPreference.hasSeenConsent
    @State private var profile: UserTasteProfile? = BookTasteProfileStore.load()
    @State private var dismissedIDs = BookRecommendationPreference.dismissedBookIDs
    @State private var mediaFilter: RecommendationMediaFilter = .all
    @State private var batchSeed = 0
    @State private var isComputing = false

    init(
        discoverViewModel: DiscoverViewModel,
        container: DependencyContainer,
        onSelectBook: @escaping (SearchBookItem) -> Void
    ) {
        self.discoverViewModel = discoverViewModel
        self.onSelectBook = onSelectBook
        _historyViewModel = StateObject(wrappedValue: ReadingHistoryViewModel(
            progressRepository: container.progressRepository,
            sourceRepository: container.sourceRepository,
            localBookLibrary: container.localBookLibrary
        ))
    }

    private var candidates: [SearchBookItem] { discoverViewModel.items }

    private var excludedTitles: Set<String> {
        var titles = Set(profile?.recentBookTitles ?? [])
        for item in historyViewModel.items {
            titles.insert(BookRankingEngine.normalized(item.title))
        }
        return titles
    }

    private var recommendations: [RecommendedBook] {
        BookRankingEngine.rank(
            candidates: candidates,
            profile: enabled ? profile : nil,
            excludedTitles: excludedTitles,
            dismissedIDs: dismissedIDs,
            mediaFilter: mediaFilter,
            seed: batchSeed,
            limit: 40
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !hasSeenConsent {
                consentCard
                    .padding(.horizontal, AppSpacing.standard)
                    .padding(.top, 12)
            }

            header
                .padding(.horizontal, AppSpacing.standard)
                .padding(.top, hasSeenConsent ? 12 : 10)

            filterBar
                .padding(.horizontal, AppSpacing.standard)
                .padding(.top, 10)

            if isComputing && recommendations.isEmpty {
                AppPageStateView(kind: .loading, title: String(localized: "正在整理推荐…"))
                    .padding(.top, 40)
            } else if recommendations.isEmpty {
                AppPageStateView(
                    kind: .empty,
                    title: String(localized: "当前书源暂无可推荐书籍"),
                    systemImage: "sparkles",
                    actionTitle: String(localized: "换一批"),
                    action: { batchSeed += 1 }
                )
                .padding(.top, 30)
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(recommendations) { entry in
                        recommendationRow(entry)
                    }
                }
                .padding(.top, 8)
            }
        }
        .accessibilityIdentifier("recommendations.scroll")
        .task {
            await discoverViewModel.loadIfNeeded()
        }
        .task(id: enabled) {
            await rebuildProfileIfNeeded()
        }
        .onChangeCompat(of: candidates.count) { _ in
            Task { await rebuildProfileIfNeeded() }
        }
    }

    // MARK: 首次明示授权

    private var consentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(String(localized: "个性化推荐 · 隐私说明"), systemImage: "hand.raised.fill")
                .font(.headline)
            Text("开启后，仅在本机根据阅读、听书与漫画时长生成题材偏好，不上传书名、阅读记录或任何正文。可随时关闭并一键清除画像；关闭后显示热门榜单。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button(String(localized: "开启个性化推荐")) {
                    BookRecommendationPreference.hasSeenConsent = true
                    BookRecommendationPreference.isEnabled = true
                    hasSeenConsent = true
                    enabled = true
                    AppHaptics.selection()
                    Task { await rebuildProfileIfNeeded() }
                }
                .buttonStyle(.borderedProminent)

                Button(String(localized: "暂不开启")) {
                    BookRecommendationPreference.hasSeenConsent = true
                    BookRecommendationPreference.isEnabled = false
                    hasSeenConsent = true
                    enabled = false
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(.secondarySystemBackground))
        )
    }

    // MARK: 头部与筛选

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(enabled ? String(localized: "为你推荐") : String(localized: "热门书籍"))
                    .font(.title3.weight(.semibold))
                Text(enabled
                     ? String(localized: "基于本机阅读偏好 · 不上传记录")
                     : String(localized: "开启个性化后按你的口味排序"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if enabled {
                Button {
                    BookRecommendationPreference.clearProfile()
                    enabled = false
                    profile = nil
                    dismissedIDs = []
                    batchSeed += 1
                } label: {
                    Label(String(localized: "清除画像"), systemImage: "trash.slash")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("recommendations.clearProfile")
            } else if hasSeenConsent {
                Button(String(localized: "开启推荐")) {
                    BookRecommendationPreference.isEnabled = true
                    enabled = true
                    Task { await rebuildProfileIfNeeded() }
                }
                .font(.caption)
                .buttonStyle(.bordered)
            }
        }
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(RecommendationMediaFilter.allCases) { filter in
                        Button(filter.rawValue) {
                            mediaFilter = filter
                            AppHaptics.selection()
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(mediaFilter == filter
                                ? Color.accentColor.opacity(0.18)
                                : Color(.secondarySystemBackground))
                        )
                        .foregroundStyle(mediaFilter == filter ? Color.accentColor : Color.primary)
                        .buttonStyle(.plain)
                    }
                }
            }
            Button {
                batchSeed += 1
                AppHaptics.selection()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 30, height: 30)
                    .background(Capsule().fill(Color(.secondarySystemBackground)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("换一批"))
            .accessibilityIdentifier("recommendations.shuffle")
        }
    }

    // MARK: 单条推荐

    private func recommendationRow(_ entry: RecommendedBook) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                onSelectBook(entry.item)
            } label: {
                AppBookFeedRow(item: entry.item, showsDescription: true)
            }
            .buttonStyle(AppRowHighlightButtonStyle())

            HStack(spacing: 8) {
                Label(entry.reason, systemImage: "sparkles")
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button {
                    BookRecommendationPreference.dismiss(entry.item.id)
                    BookRecommendationPreference.dismiss(entry.item.searchResultID)
                    BookRecommendationPreference.dismiss(BookRankingEngine.normalized(entry.item.bookName))
                    dismissedIDs = BookRecommendationPreference.dismissedBookIDs
                } label: {
                    Label(String(localized: "不感兴趣"), systemImage: "xmark.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("recommendations.dismiss")
            }
            .padding(.horizontal, AppSpacing.standard)
            .padding(.bottom, 10)

            Divider()
                .inkHairlineIfRefined()
                .padding(.leading, AppBookFeedRow.dividerLeadingInset)
        }
    }

    // MARK: 画像刷新

    @MainActor
    private func rebuildProfileIfNeeded() async {
        guard BookRecommendationPreference.isEnabled else { return }
        isComputing = true
        let built = await BookTasteProfileBuilder.build(
            stats: container.readingStatsRepository,
            history: historyViewModel,
            candidates: candidates
        )
        profile = built
        isComputing = false
    }
}
