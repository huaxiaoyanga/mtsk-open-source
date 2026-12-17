//
//  UnifiedComponents.swift
//  mtsk
//
//  统一UI组件 - 卡片、列表项、分隔线、标签等
//  解决不一致问题
//

import SwiftUI

// MARK: - 统一卡片容器

/// 卡片样式
enum AppCardStyle {
    /// 标准卡片: 圆角、阴影、背景
    case standard
    /// 扁平卡片: 只有边框，无阴影 (纸墨风格)
    case flat
    /// 分组卡片: 系统Form样式
    case grouped
    
    var cornerRadius: CGFloat {
        switch self {
        case .standard, .flat: return 12
        case .grouped: return 10
        }
    }
    
    var hasShadow: Bool {
        self == .standard
    }
}

/// 统一卡片容器
struct AppCard<Content: View>: View {
    let style: AppCardStyle
    let padding: EdgeInsets
    @ViewBuilder let content: () -> Content
    
    init(
        style: AppCardStyle = .standard,
        padding: EdgeInsets = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16),
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.style = style
        self.padding = padding
        self.content = content
    }
    
    var body: some View {
        content()
            .padding(padding)
            .background {
                RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
                    .fill(backgroundColor)
                    .overlay {
                        if style == .flat {
                            RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)
                                .strokeBorder(Color(uiColor: .separator), lineWidth: 0.5)
                        }
                    }
                    .shadow(
                        color: style.hasShadow ? Color.black.opacity(0.08) : .clear,
                        radius: 8,
                        y: 2
                    )
            }
    }
    
    private var backgroundColor: Color {
        switch style {
        case .standard, .grouped:
            return Color(uiColor: .secondarySystemGroupedBackground)
        case .flat:
            return Color(uiColor: .systemBackground)
        }
    }
}

// MARK: - 统一列表行

/// 列表行样式
enum AppListRowStyle {
    /// 标准行: 44pt 高度
    case standard
    /// 高行: 50pt 高度 (纸墨)
    case tall
    /// 紧凑行: 36pt 高度
    case compact
    
    var height: CGFloat {
        switch self {
        case .standard: return 44
        case .tall: return 50
        case .compact: return 36
        }
    }
}

/// 统一列表行容器
struct AppListRow<Content: View>: View {
    let style: AppListRowStyle
    let showsChevron: Bool
    let showsSeparator: Bool
    @ViewBuilder let content: () -> Content
    
    init(
        style: AppListRowStyle = .standard,
        showsChevron: Bool = false,
        showsSeparator: Bool = true,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.style = style
        self.showsChevron = showsChevron
        self.showsSeparator = showsSeparator
        self.content = content
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                content()
                
                if showsChevron {
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.secondary.opacity(0.6))
                }
            }
            .frame(minHeight: style.height)
            .padding(.horizontal, 16)
            
            if showsSeparator {
                AppDivider()
                    .padding(.leading, 16)
            }
        }
    }
}

// MARK: - 统一分隔线

/// 统一分隔线
struct AppDivider: View {
    var color: Color?
    var thickness: CGFloat = 0.5
    
    var body: some View {
        Rectangle()
            .fill(resolvedColor)
            .frame(height: thickness)
    }
    
    private var resolvedColor: Color {
        color ?? Color(uiColor: .separator)
    }
}

// MARK: - 统一标签

/// 标签样式
enum AppBadgeStyle {
    /// 主色标签 (强调)
    case primary
    /// 次色标签 (信息)
    case secondary
    /// 成功标签 (绿色)
    case success
    /// 警告标签 (橙色)
    case warning
    /// 错误标签 (红色)
    case error
    /// 灰色标签 (中性)
    case neutral
    
    var backgroundColor: Color {
        switch self {
        case .primary: return Color.accentColor.opacity(0.15)
        case .secondary: return Color.secondary.opacity(0.15)
        case .success: return Color.green.opacity(0.15)
        case .warning: return Color.orange.opacity(0.15)
        case .error: return Color.red.opacity(0.15)
        case .neutral: return Color(uiColor: .systemGray5)
        }
    }
    
    var textColor: Color {
        switch self {
        case .primary: return Color.accentColor
        case .secondary: return Color.secondary
        case .success: return Color.green
        case .warning: return Color.orange
        case .error: return Color.red
        case .neutral: return Color(uiColor: .systemGray)
        }
    }
}

/// 统一标签/徽章
struct AppBadge: View {
    let text: String
    let style: AppBadgeStyle
    var size: AppBadgeSize = .medium
    
    enum AppBadgeSize {
        case small   // 10pt text
        case medium  // 12pt text
        case large   // 14pt text
        
        var fontSize: CGFloat {
            switch self {
            case .small: return 10
            case .medium: return 12
            case .large: return 14
            }
        }
        
        var padding: EdgeInsets {
            switch self {
            case .small: return EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6)
            case .medium: return EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8)
            case .large: return EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10)
            }
        }
    }
    
    var body: some View {
        Text(text)
            .font(.system(size: size.fontSize, weight: .semibold))
            .foregroundStyle(style.textColor)
            .padding(size.padding)
            .background(
                Capsule()
                    .fill(style.backgroundColor)
            )
    }
}

// MARK: - 统一空状态

/// 空状态样式
struct AppEmptyState: View {
    let icon: String
    let title: String
    let message: String?
    var action: (() -> Void)?
    var actionTitle: String?
    
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 48, weight: .light))
                .foregroundStyle(Color.secondary)
            
            Text(title)
                .appFont(size: 18, weight: .semibold)
                .foregroundStyle(.primary)
            
            if let message {
                Text(message)
                    .appFont(size: 15)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            
            if let action, let actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .appFont(size: 15, weight: .medium)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(Color.accentColor)
                        )
                        .foregroundStyle(.white)
                }
                .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 统一加载指示器

/// 统一加载指示器
struct AppLoadingIndicator: View {
    let message: String?
    
    init(message: String? = nil) {
        self.message = message
    }
    
    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
                .progressViewStyle(.circular)
            
            if let message {
                Text(message)
                    .appFont(size: 14)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 统一Section标题

/// Section标题样式
struct AppSectionHeader: View {
    let title: String
    var action: (() -> Void)?
    var actionTitle: String?
    
    var body: some View {
        HStack {
            Text(title)
                .appFont(size: 13, weight: .semibold)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            
            Spacer()
            
            if let action, let actionTitle {
                Button(action: action) {
                    Text(actionTitle)
                        .appFont(size: 13, weight: .medium)
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

// MARK: - Note: AppSearchBar已存在于AppSearchBar.swift，此处不重复定义
