import SwiftUI

/// Unified HUD toast banner used across root notifications, site manager, and script toasts.
struct AppToastBanner: View {
    let message: String
    var lineLimit: Int = 6

    var body: some View {
        Text(message)
            .appChromeFont(size: 14, weight: .medium)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .lineLimit(lineLimit)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background {
                // 新版 HUD 是毛玻璃上叠半透明墨色（token 里的 hudMaterial，之前没人读）；经典是实色。
                let shape = RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous)
                if AppSkinTokens.active.hudMaterial == .ultraThin {
                    shape.fill(.ultraThinMaterial).overlay(shape.fill(AppPalette.hudBackground))
                } else {
                    shape.fill(AppPalette.hudBackground)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppRadius.medium, style: .continuous)
                    .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.18), radius: 10, x: 0, y: 4)
            .appAnnounces(message)
    }
}

private struct AppToastModifier: ViewModifier {
    let message: String?
    var bottomPadding: CGFloat = 28

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let message, !message.isEmpty {
                AppToastBanner(message: message)
                    .padding(.horizontal, AppSpacing.extraLarge)
                    .padding(.bottom, bottomPadding)
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(AppMotion.standard, value: message)
    }
}

extension View {
    /// Presents a transient bottom HUD toast with unified styling and motion.
    func appToast(message: String?, bottomPadding: CGFloat = 28) -> some View {
        modifier(AppToastModifier(message: message, bottomPadding: bottomPadding))
    }
}
