import Foundation

enum SourceExecutionPrioritizer {
    static func prioritize(_ sources: [StoredSource]) -> [StoredSource] {
        guard sources.count > 1 else {
            return sources
        }

        var bestByGroup: [String: StoredSource] = [:]
        for source in sources {
            let groupKey = executionGroupKey(for: source)
            if let existing = bestByGroup[groupKey] {
                if isPreferred(source, over: existing) {
                    bestByGroup[groupKey] = source
                }
            } else {
                bestByGroup[groupKey] = source
            }
        }

        return bestByGroup.values.sorted { lhs, rhs in
            isPreferred(lhs, over: rhs)
        }
    }

    static func preferredExecutionSource(for source: StoredSource, within candidates: [StoredSource]) -> StoredSource {
        let groupKey = executionGroupKey(for: source)
        let siblings = candidates.filter { executionGroupKey(for: $0) == groupKey }
        guard !siblings.isEmpty else {
            return source
        }
        return siblings.sorted { lhs, rhs in
            isPreferred(lhs, over: rhs)
        }.first ?? source
    }

    private static func isPreferred(_ lhs: StoredSource, over rhs: StoredSource) -> Bool {
        let lhsQuality = chapterListQualityScore(lhs.normalized.chapterList)
        let rhsQuality = chapterListQualityScore(rhs.normalized.chapterList)
        if lhsQuality != rhsQuality {
            return lhsQuality > rhsQuality
        }
        if lhs.normalized.weight != rhs.normalized.weight {
            return lhs.normalized.weight > rhs.normalized.weight
        }
        if lhs.updatedAt != rhs.updatedAt {
            return lhs.updatedAt > rhs.updatedAt
        }
        return lhs.alias.localizedStandardCompare(rhs.alias) == .orderedAscending
    }

    private static func executionGroupKey(for source: StoredSource) -> String {
        let nameKey = normalizedExecutionName(source.source.sourceName)
        let hostKey = executionHostFamily(from: source.source.sourceUrl)
        if !nameKey.isEmpty, !hostKey.isEmpty {
            return "\(nameKey)|\(hostKey)"
        }
        if !nameKey.isEmpty { return nameKey }
        if !hostKey.isEmpty { return hostKey }
        return source.alias.lowercased()
    }

    private static func normalizedExecutionName(_ value: String) -> String {
        var normalized = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .lowercased()
        normalized = normalized.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        normalized = normalized.replacingOccurrences(of: "[^\\p{L}\\p{N}\\p{Han}]+", with: "", options: .regularExpression)
        if normalized.range(of: "\\p{Han}", options: .regularExpression) != nil {
            normalized = normalized.replacingOccurrences(of: "^[a-z0-9]{1,2}", with: "", options: .regularExpression)
            normalized = normalized.replacingOccurrences(of: "[a-z0-9]{1,2}$", with: "", options: .regularExpression)
        }
        return normalized
    }

    private static func executionHostFamily(from urlString: String) -> String {
        guard let host = URLComponents(string: urlString)?.host?.lowercased(), !host.isEmpty else {
            return ""
        }

        var normalizedHost = host
        let prefixes = ["www.", "m.", "wap."]
        var stripped = true
        while stripped {
            stripped = false
            for prefix in prefixes where normalizedHost.hasPrefix(prefix) {
                normalizedHost.removeFirst(prefix.count)
                stripped = true
            }
        }

        let segments = normalizedHost.split(separator: ".")
        if segments.count >= 2 {
            return segments.suffix(2).joined(separator: ".")
        }
        return normalizedHost
    }

    private static func chapterListQualityScore(_ action: NormalizedSourceAction) -> Int {
        let list = normalizedExpression(action.list)
        let chapterURL = normalizedExpression(action.url)
        let nextPage = normalizedExpression(action.nextPageUrl)
        let requestInfo = normalizedExpression(action.requestInfo)
        var score = 0

        if list.contains("chapter") { score += 40 }
        if list.contains("id='list'") || list.contains("id=\"list\"") { score += 12 }
        if list.contains("(//ul)[2]") { score -= 70 }

        if chapterURL == "//@href" || chapterURL == "/@href" {
            score -= 25
        } else if chapterURL.contains("//a/@href") || chapterURL.contains("/a/@href") {
            score += 16
        } else if chapterURL.contains("@href") {
            score += 4
        }

        if nextPage.contains("下一页") { score += 4 }
        if requestInfo.contains("%@page")
            || requestInfo.contains("{{page}}")
            || requestInfo.contains("{page}") {
            score += 8
        }
        return score
    }

    private static func normalizedExpression(_ value: String?) -> String {
        (value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
    }
}
