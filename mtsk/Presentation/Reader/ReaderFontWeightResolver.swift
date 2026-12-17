//
//  ReaderFontWeightResolver.swift
//  mtsk
//
//  Unified font weight and boldness resolver for reader engine.
//

import CoreText
import Foundation
#if canImport(UIKit)
import UIKit

public enum ReaderFontWeightResolver {
    private static let cascadeCache: NSCache<NSArray, UIFont> = {
        let cache = NSCache<NSArray, UIFont>()
        cache.countLimit = 128
        return cache
    }()

    public static func uiFontWeight(for weightValue: Double) -> UIFont.Weight {
        let rounded = Int(weightValue.rounded())
        switch rounded {
        case ...(-3): return .ultraLight
        case -2: return .thin
        case -1: return .light
        case 0: return .regular
        case 1: return .medium
        case 2: return .semibold
        case 3: return .bold
        case 4: return .heavy
        default: return .black
        }
    }

    public static func weightDescription(for weightValue: Double) -> String {
        let rounded = Int(weightValue.rounded())
        switch rounded {
        case ...(-3): return "极细"
        case -2: return "纤细"
        case -1: return "偏细"
        case 0: return "标准"
        case 1: return "中等"
        case 2: return "半粗"
        case 3: return "加粗"
        case 4: return "特粗"
        case 5: return "浓重"
        default: return "极黑"
        }
    }

    public static func resolvedFont(
        name: String,
        size: CGFloat,
        weight: Double
    ) -> (font: UIFont, syntheticStrokeWidth: CGFloat?) {
        let targetUIWeight = uiFontWeight(for: weight)
        if name.isEmpty {
            let base = UIFont.systemFont(ofSize: size, weight: targetUIWeight)
            let stroke = (weight >= 6) ? CGFloat(-1.2) : nil
            return (base, stroke)
        }

        guard let custom = UIFont(name: name, size: size) else {
            let base = UIFont.systemFont(ofSize: size, weight: targetUIWeight)
            let stroke = (weight >= 6) ? CGFloat(-1.2) : nil
            return (base, stroke)
        }

        if weight == 0 {
            return (applyingFallbackCascade(to: custom, weight: targetUIWeight), nil)
        }

        // Try to obtain a face with target weight within the same font family
        let descriptor = custom.fontDescriptor.addingAttributes([
            .traits: [UIFontDescriptor.TraitKey.weight: targetUIWeight.rawValue]
        ])
        let candidate = UIFont(descriptor: descriptor, size: size)

        // Check if font descriptor successfully resolved to a different face
        if candidate.fontName != custom.fontName {
            let stroke = (weight >= 6) ? CGFloat(-1.2) : nil
            return (applyingFallbackCascade(to: candidate, weight: targetUIWeight), stroke)
        }

        // For single-face custom fonts:
        if weight > 0 {
            // Negative stroke width in CoreText strokes and fills the glyph in foreground color
            let syntheticStroke = -CGFloat(weight) * 0.75
            return (applyingFallbackCascade(to: custom, weight: targetUIWeight), syntheticStroke)
        }

        return (applyingFallbackCascade(to: candidate, weight: targetUIWeight), nil)
    }

    /// Attaches an ordered `kCTFontCascadeListAttribute` fallback chain onto a custom font so missing
    /// CJK punctuation, math/technical symbols, and rare CJK ideographs fall back consistently without
    /// abrupt line-height jitter.
    public static func applyingFallbackCascade(to font: UIFont, weight: UIFont.Weight = .regular) -> UIFont {
        let cacheKey: NSArray = [font.fontDescriptor, NSNumber(value: Double(font.pointSize)), NSNumber(value: Double(weight.rawValue))]
        if let cached = cascadeCache.object(forKey: cacheKey) { return cached }

        let cascadeDescriptors = fallbackCascadeDescriptors(for: font, weight: weight)
        guard !cascadeDescriptors.isEmpty else { return font }

        let updatedDescriptor = font.fontDescriptor.addingAttributes([
            .cascadeList: cascadeDescriptors
        ])
        let resolved = UIFont(descriptor: updatedDescriptor, size: font.pointSize)

        cascadeCache.setObject(resolved, forKey: cacheKey)
        return resolved
    }

    static func fallbackCascadeNames(for fontName: String, familyName: String) -> [String] {
        let lower = (fontName + " " + familyName).lowercased()
        let isSerif = lower.contains("song") || lower.contains("serif") || lower.contains("mincho")
            || lower.contains("kai") || lower.contains("fangsong") || lower.contains("georgia")
            || lower.contains("times") || lower.contains("palatino") || lower.contains("baskerville")
            || lower.contains("宋") || lower.contains("楷") || lower.contains("明")

        var candidates: [String] = []
        if isSerif && !lower.contains("sans") {
            candidates.append(contentsOf: ["STSongti-SC-Regular", "Songti SC", "PingFangSC-Regular"])
        } else {
            candidates.append(contentsOf: ["PingFangSC-Regular", "STHeitiSC-Light"])
        }
        candidates.append(contentsOf: ["Menlo-Regular", "AppleSymbols", "HiraginoSans-W3", "STSong"])

        var seen = Set<String>([fontName])
        return candidates.filter { name in
            guard seen.insert(name).inserted else { return false }
            return UIFont(name: name, size: 16) != nil
        }
    }

    private static func fallbackCascadeDescriptors(for font: UIFont, weight: UIFont.Weight) -> [UIFontDescriptor] {
        let names = fallbackCascadeNames(for: font.fontName, familyName: font.familyName)
        var descriptors = names.map { name -> UIFontDescriptor in
            UIFontDescriptor(name: name, size: font.pointSize)
        }
        // Always append system font descriptor matching target weight for broadest Unicode/rare CJK coverage.
        let systemDescriptor = UIFont.systemFont(ofSize: font.pointSize, weight: weight).fontDescriptor
        if !descriptors.contains(where: { $0.postscriptName == systemDescriptor.postscriptName }) {
            descriptors.append(systemDescriptor)
        }
        return descriptors
    }
}
#endif
