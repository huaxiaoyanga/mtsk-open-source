//
//  SpeechCueProgressEstimator.swift
//  mtsk
//
//  句内跟读进度：把「这一句已经读到哪」统一成 0...1，驱动听书页的逐字扫光。
//
//  - 系统语音：`willSpeakRange` 给出正在读的字词，直接按 UTF-16 位置换算。
//  - AI 音频：只有这一句的起止时间。朗读速度并不均匀——标点处有停顿、空白不发音，
//    所以按「字权重」把时长分给每个字，再把时间进度反推成字符进度。
//

import Foundation

enum SpeechCueProgressEstimator {
    /// 单个 UTF-16 单元的朗读权重（相对一个汉字）。
    static func weight(of unit: unichar) -> Double {
        switch unit {
        case 0x20, 0x09, 0x0A, 0x0D, 0x3000, 0xA0:
            return 0
        case 0xFF0C, 0x3001, 0x002C, 0xFF1A, 0x003A, 0x00B7, 0x30FB:   // ，、,：:·・
            return 0.6
        case 0x3002, 0xFF01, 0xFF1F, 0x0021, 0x003F, 0xFF1B, 0x003B, 0x2026, 0x002E:   // 。！？!?；;….
            return 1.0
        case 0x201C, 0x201D, 0x2018, 0x2019, 0x300C, 0x300D, 0x300E, 0x300F,
             0xFF08, 0xFF09, 0x0028, 0x0029, 0x300A, 0x300B, 0x0022, 0x0027:  // 引号括号书名号
            return 0.1
        case 0xD800...0xDBFF:
            // 代理对的高位单元承担整个字的权重，低位单元为 0，保证 emoji / 生僻字不被算两次。
            return 1
        case 0xDC00...0xDFFF:
            return 0
        default:
            // 拉丁字母读得比汉字快得多，大约三个字母一个汉字的时长。
            if unit < 0x80 { return 0.35 }
            return 1
        }
    }

    /// 时间进度 → 已读字符数（UTF-16 单元，落在完整字符边界上）。
    static func spokenLength(forTimeFraction fraction: Double, text: String) -> Int {
        let units = Array(text.utf16)
        guard !units.isEmpty else { return 0 }
        let clamped = min(max(fraction.isFinite ? fraction : 0, 0), 1)
        if clamped >= 1 { return units.count }
        let weights = units.map(weight(of:))
        let total = weights.reduce(0, +)
        guard total > 0 else { return clamped >= 0.5 ? units.count : 0 }

        let target = total * clamped
        var accumulated = 0.0
        for (index, value) in weights.enumerated() {
            // 一个字读到一半才算读到它，扫光不会提前跳到下一个字。
            if accumulated + value / 2 > target { return alignedToCharacter(index, in: units) }
            accumulated += value
        }
        return units.count
    }

    /// AI 音频：用这一句的起止时间与当前播放时间算出字符进度（0...1）。
    static func timedFraction(cue: SpeechCue, playbackTime: TimeInterval) -> Double? {
        guard let start = cue.startTime, let end = cue.endTime, end > start else { return nil }
        let timeFraction = (playbackTime - start) / (end - start)
        let length = (cue.text as NSString).length
        guard length > 0 else { return nil }
        return Double(spokenLength(forTimeFraction: timeFraction, text: cue.text)) / Double(length)
    }

    /// 系统语音：`willSpeakRange` 是整章绝对 UTF-16 范围，正在读的那个词算作已读。
    static func rangeFraction(cue: SpeechCue, spokenRange: NSRange) -> Double? {
        let cueRange = cue.sourceUTF16Range
        guard cueRange.length > 0 else { return nil }
        let spokenEnd = spokenRange.location + spokenRange.length
        guard spokenEnd >= cueRange.location, spokenRange.location <= cueRange.location + cueRange.length else { return nil }
        return min(max(Double(spokenEnd - cueRange.location) / Double(cueRange.length), 0), 1)
    }

    private static func alignedToCharacter(_ index: Int, in units: [unichar]) -> Int {
        if index > 0, index < units.count, (0xDC00...0xDFFF).contains(units[index]) { return index - 1 }
        return index
    }
}
