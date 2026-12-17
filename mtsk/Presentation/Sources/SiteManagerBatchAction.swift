import Foundation

enum SiteManagerBatchAction {
    case export
    case flipAvailability
    case delete
    case check

    var unavailableMessage: String {
        switch self {
        case .export:
            "批量导出需要先接入 iOS 导出管线"
        case .flipAvailability:
            "批量启停需要先接入批量变更事务"
        case .delete:
            "批量删除需要确认流和可恢复策略"
        case .check:
            "批量检测需要接入调试队列"
        }
    }
}
