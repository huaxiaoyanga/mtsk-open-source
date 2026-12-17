import SwiftUI

/// iOS 26 「Liquid Glass」的统一入口。
///
/// 部署目标仍是 iOS 15：iOS 26 及以上用系统玻璃（可带主色），更低版本退回纯色/材质，
/// 版面尺寸完全一致，只有质感不同。各处只调这里的修饰符，不直接写 `glassEffect`，
/// 这样低版本兜底和以后统一调整都只改一处。
extension View {
    /// 给视图加上玻璃背景。
    /// - Parameters:
    ///   - shape: 玻璃的形状（胶囊、圆角矩形等）。
    ///   - tint: 彩色玻璃的主色；为 nil 时是普通玻璃。
    ///   - fallback: iOS 26 以下使用的填充色；为 nil 时用超薄材质。
    ///   - interactive: 按下时有系统的光效反馈（用于可点击的控件）。
    @ViewBuilder
    func appGlass<S: Shape>(
        in shape: S,
        tint: Color? = nil,
        fallback: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                self.glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
            } else {
                self.glassEffect(.regular.interactive(interactive), in: shape)
            }
        } else if let fallback {
            self.background(shape.fill(fallback))
        } else {
            self.background(shape.fill(.ultraThinMaterial))
        }
    }
}

/// 把相邻的玻璃元素放进同一个容器：iOS 26 上它们会共享采样、靠近时融合；低版本原样排版。
struct AppGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing, content: content)
        } else {
            content()
        }
    }
}
