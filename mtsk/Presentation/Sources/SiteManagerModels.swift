//
//  SiteManagerModels.swift
//  mtsk
//
//  Split from SiteManagerReplicaView.swift.
//

import SwiftUI

enum SiteReplicaStateFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case enabled = "启用"
    case disabled = "禁用"

    var id: String { rawValue }
}

/// 按书源格式筛（香色 / 阅读 / JS），与启用状态、搜索叠加。
enum SiteReplicaFormatFilter: String, CaseIterable, Identifiable {
    case all = "全部格式"
    case xiangse = "香色"
    case legado = "阅读"
    case js = "JS"

    var id: String { rawValue }

    var format: SourceFormat? {
        switch self {
        case .all: return nil
        case .xiangse: return .xiangse
        case .legado: return .legado
        case .js: return .js
        }
    }
}

enum SiteReplicaType: String, CaseIterable, Identifiable {
    case text = "文本/小说"
    case comic = "图片/漫画/壁纸"
    case audio = "音频/音乐/听书"
    case video = "视频/电影/电视剧"

    var id: String { rawValue }

    var sourceTypeValue: String {
        switch self {
        case .text:
            return "text"
        case .comic:
            return "comic"
        case .audio:
            return "audio"
        case .video:
            return "video"
        }
    }

    init(sourceTypeValue: String) {
        switch sourceTypeValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "comic":
            self = .comic
        case "audio":
            self = .audio
        case "video":
            self = .video
        default:
            self = .text
        }
    }
}
