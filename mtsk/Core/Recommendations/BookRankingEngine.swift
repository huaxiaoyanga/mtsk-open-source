import Foundation

/// 端侧排序引擎：候选全部来自用户已接入书源的当前发现数据，不联网、不缓存正文。
/// 无画像 / 用户关闭个性化时，退化为稳定的热度榜单排序。
enum BookRankingEngine {
    static func rank(
        candidates: [SearchBookItem],
        profile: UserTasteProfile?,
        excludedTitles: Set<String>,
        dismissedIDs: Set<String>,
        mediaFilter: RecommendationMediaFilter = .all,
        seed: Int = 0,
        limit: Int = 40
    ) -> [RecommendedBook] {
        let personalized = profile.map { !$0.isEmpty } ?? false
        let maxGenre = max(1.0, profile?.genreWeights.values.max() ?? 1.0)
        let maxAuthor = max(1.0, profile?.authorWeights.values.max() ?? 1.0)
        let maxMedia = max(1.0, profile?.mediaWeights.values.max() ?? 1.0)
        let topTitle = profile?.representativeTitles.first

        let scored: [RecommendedBook] = candidates
            .filter { mediaFilter.matches($0) }
            .filter { item in
                let title = normalized(item.bookName)
                if excludedTitles.contains(title) { return false }
                if dismissedIDs.contains(item.id) || dismissedIDs.contains(item.searchResultID) { return false }
                if dismissedIDs.contains(title) { return false }
                return true
            }
            .map { item in
                let genre = BookRecommendationGenre.normalize(item.category, description: item.desc)
                var score = 0.0
                var reason = String(localized: "来自当前书源热门榜单")

                if personalized, let profile {
                    var genreHit = 0.0
                    var authorHit = 0.0
                    if let genre, let weight = profile.genreWeights[genre] {
                        genreHit = weight / maxGenre
                        score += genreHit * 3.0
                    }
                    if let author = item.author, let weight = profile.authorWeights[author] {
                        authorHit = weight / maxAuthor
                        score += authorHit * 1.4
                    }
                    if let mediaKey = mediaKey(for: item), let weight = profile.mediaWeights[mediaKey] {
                        score += (weight / maxMedia) * 0.9
                    }
                    if genreHit > 0.15, let topTitle {
                        reason = String(localized: "与你常读的《\(topTitle)》同题材 · \(genre)")
                    } else if authorHit > 0.15, let topTitle {
                        reason = String(localized: "你读过《\(topTitle)》作者的作品")
                    } else if let genre {
                        reason = String(localized: "探索新题材 · \(genre)")
                    }
                } else if let genre {
                    reason = String(localized: "热门 · \(genre)")
                }

                // 热度与来源数提供稳定基线；探索扰动让「换一批」有可见变化，但不压过口味信号。
                score += log1p(Double(max(0, item.weight))) * 0.18
                score += log1p(Double(max(1, item.originCount))) * 0.12
                score += stableJitter(item.id, seed: seed) * (personalized ? 0.25 : 0.05)
                return RecommendedBook(item: item, score: score, reason: reason, genre: genre)
            }
            .sorted { $0.score > $1.score }

        // 多样性打散：同一题材连续不超过 2 本，避免整页被单一题材刷屏；同时保证不重复。
        var result: [RecommendedBook] = []
        var used = Set<String>()
        var recentGenres: [String] = []
        for candidate in scored {
            if result.count >= limit { break }
            if used.contains(candidate.item.id) { continue }
            if let genre = candidate.genre {
                let consecutive = recentGenres.reversed().prefix(while: { $0 == genre }).count
                if consecutive >= 2 {
                    guard let alternative = scored.first(where: {
                        !used.contains($0.item.id) && $0.genre != genre
                    }) else { continue }
                    result.append(alternative)
                    used.insert(alternative.item.id)
                    recentGenres.append(alternative.genre ?? "")
                    continue
                }
                recentGenres.append(genre)
            } else {
                recentGenres.append("")
            }
            result.append(candidate)
            used.insert(candidate.item.id)
        }
        return result
    }

    static func normalized(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "《", with: "")
            .replacingOccurrences(of: "》", with: "")
            .lowercased()
    }

    private static func mediaKey(for item: SearchBookItem) -> String? {
        let kind = (item.sourceType ?? "").lowercased()
        if kind.contains("comic") || kind.contains("manga") { return ReadingMediaType.comic.rawValue }
        if kind.contains("audio") { return ReadingMediaType.audiobook.rawValue }
        return ReadingMediaType.text.rawValue
    }

    /// 稳定伪随机：同一本书 + 同一 seed 永远返回同一扰动，不随刷新次序抖动。
    private static func stableJitter(_ id: String, seed: Int) -> Double {
        var hash = UInt64(bitPattern: Int64(seed)) &* 1_461_499_370_155_953_265
        for scalar in id.unicodeScalars {
            hash ^= UInt64(scalar.value)
            hash = hash &* 1_461_499_370_155_953_265
        }
        return Double(hash % 10_000) / 10_000.0
    }
}
