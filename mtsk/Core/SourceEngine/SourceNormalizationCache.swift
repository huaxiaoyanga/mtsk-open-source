//
//  SourceNormalizationCache.swift
//  mtsk
//
//  P0 Optimization: Pre-compute and cache SourceNormalizer results
//  to avoid re-normalizing on every source access.
//

import Foundation

/// Thread-safe cache for normalized book sources.
/// Prevents redundant normalization of sources that are accessed frequently.
actor SourceNormalizationCache {
    static let shared = SourceNormalizationCache()

    /// Maximum number of sources to cache
    private let maxCacheSize = 100

    /// Cache storage: keyed by source URL (the unique identifier)
    private var cache: [String: CachedNormalizedSource] = [:]

    /// LRU tracking: ordered list of keys (oldest first)
    private var accessOrder: [String] = []

    struct CachedNormalizedSource: Sendable {
        let normalized: NormalizedBookSource
        let sourceHash: Int  // Hash of source content for invalidation
        let normalizedHash: Int  // Hash of normalized result for validation
        let cachedAt: Date

        var isValid: Bool {
            // Cache entries older than 24 hours should be refreshed
            Date().timeIntervalSince(cachedAt) < 86400
        }
    }

    /// Get cached normalized source if still valid
    func get(for sourceUrl: String, sourceHash: Int) -> NormalizedBookSource? {
        let key = normalizedKey(sourceUrl)

        guard let cached = cache[key] else {
            return nil
        }

        // Check if source has changed
        guard cached.sourceHash == sourceHash else {
            // Source changed, invalidate cache
            cache.removeValue(forKey: key)
            accessOrder.removeAll { $0 == key }
            return nil
        }

        // Update LRU order
        if let index = accessOrder.firstIndex(of: key) {
            accessOrder.remove(at: index)
            accessOrder.append(key)
        }

        return cached.normalized
    }

    /// Store a normalized source in cache
    func set(_ normalized: NormalizedBookSource, for sourceUrl: String, sourceHash: Int) {
        let key = normalizedKey(sourceUrl)

        // Evict if at capacity
        while cache.count >= maxCacheSize && !accessOrder.isEmpty {
            let oldestKey = accessOrder.removeFirst()
            cache.removeValue(forKey: oldestKey)
        }

        // Remove existing entry if updating
        if let index = accessOrder.firstIndex(of: key) {
            accessOrder.remove(at: index)
        }

        let normalizedHash = SourceHashCalculator.computeStableHash(for: normalized)

        let cached = CachedNormalizedSource(
            normalized: normalized,
            sourceHash: sourceHash,
            normalizedHash: normalizedHash,
            cachedAt: Date()
        )

        cache[key] = cached
        accessOrder.append(key)
    }

    /// Invalidate cache for a specific source
    func invalidate(for sourceUrl: String) {
        let key = normalizedKey(sourceUrl)
        cache.removeValue(forKey: key)
        accessOrder.removeAll { $0 == key }
    }

    /// Clear all cached entries
    func clear() {
        cache.removeAll()
        accessOrder.removeAll()
    }

    /// Get current cache statistics
    func stats() -> (count: Int, maxSize: Int) {
        (cache.count, maxCacheSize)
    }

    private func normalizedKey(_ sourceUrl: String) -> String {
        sourceUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
}

// MARK: - Source Hash Calculator

/// Utility to compute hash of BookSource for cache invalidation
enum SourceHashCalculator {
    /// Compute a stable hash of a book source for cache validation
    /// Uses only the fields that affect normalization
    static func compute(for source: BookSource) -> Int {
        computeStableHash(for: source)
    }

    static func computeStableHash<T: Encodable>(for value: T) -> Int {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let text: String
        if let data = try? encoder.encode(value), let encoded = String(data: data, encoding: .utf8) {
            text = encoded
        } else {
            text = String(describing: value)
        }
        return stableHash(text)
    }

    private static func stableHash(_ text: String) -> Int {
        var hash: UInt64 = 0xcbf29ce484222325
        let prime: UInt64 = 0x100000001b3
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= prime
        }
        return Int(hash & UInt64(Int.max))
    }
}
