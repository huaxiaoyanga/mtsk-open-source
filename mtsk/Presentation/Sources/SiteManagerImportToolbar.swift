import SwiftUI

struct SiteManagerImportToolbar: View {
    let onFileImport: () -> Void
    var onCheck: (() -> Void)? = nil
    let onMore: () -> Void
    /// Compact containers hide the import entry here; it moves into 更多 so
    /// the centered title keeps readable space. Matches the <390 compact
    /// convention used by the home header metrics.
    var showsImport = true

    var body: some View {
        HStack(spacing: AppSpacing.standard) {
            if showsImport {
                Button("导入", action: onFileImport)
                    .buttonStyle(AppPressableButtonStyle())
                    .appFont(size: 16)
                    .foregroundStyle(Color.blue)
                    .accessibilityIdentifier("source.import.button")
            }

            Button("更多", action: onMore)
                .buttonStyle(AppPressableButtonStyle())
                .appFont(size: 16)
                .foregroundStyle(Color.blue)
                .accessibilityIdentifier("source.more.button")
        }
    }
}
