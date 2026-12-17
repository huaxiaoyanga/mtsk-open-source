import SwiftUI

/// 夜阑主题下的外观设置：明暗（跟随系统 / 日间 / 夜间）和默认正文纸张。
struct YelanAppearanceSettings: View {
    @Environment(\.readerSystemColorScheme) private var readerSystemColorScheme
    @AppStorage(YelanAppearance.defaultsKey) private var appearance = YelanAppearance.system.rawValue
    @AppStorage("reader.theme.index") private var readerThemeIndex = 0
    @State private var paperSelectionTask: Task<Void, Never>?
    @State private var paperSelectionError: String?

    var body: some View {
        Picker("夜阑明暗", selection: $appearance) {
            ForEach(YelanAppearance.allCases) { mode in
                Text(mode.title).tag(mode.rawValue)
            }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("yelan.appearance")
        .accessibilityValue(YelanAppearance.stored(appearance).title)
        Menu {
            readerPaletteOption("素纸", index: ReaderThemeOption.yelanPaperIndex)
            readerPaletteOption("灯影", index: ReaderThemeOption.yelanLampIndex)
            readerPaletteOption("深宵", index: ReaderThemeOption.yelanNightIndex)
            readerPaletteOption("墨夜", index: ReaderThemeOption.yelanInkIndex)
        } label: {
            HStack {
                Text("夜阑正文配色")
                Spacer()
                Text(paperTitle)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("yelan.readerPalette")
        .accessibilityValue(paperTitle)
        .onDisappear { paperSelectionTask?.cancel() }
        .alert("主题无法使用", isPresented: Binding(
            get: { paperSelectionError != nil },
            set: { if !$0 { paperSelectionError = nil } }
        )) {
            Button("好", role: .cancel) { paperSelectionError = nil }
        } message: {
            Text(paperSelectionError ?? "")
        }
    }

    private var paperTitle: String {
        let option = ReaderAppearanceLibrary.shared.theme(for: readerThemeIndex)
        return String(localized: String.LocalizationValue(option.title))
    }

    private func readerPaletteOption(_ title: LocalizedStringKey, index: Int) -> some View {
        Button {
            paperSelectionTask?.cancel()
            paperSelectionTask = Task {
                do {
                    let library = ReaderAppearanceLibrary.shared
                    try await library.selectReadingTheme(
                        library.theme(for: index), for: ReaderPreferencesStore(),
                        systemScheme: readerSystemColorScheme
                    )
                } catch is CancellationError {
                    return
                } catch {
                    paperSelectionError = error.localizedDescription
                }
            }
        } label: {
            if readerThemeIndex == index {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }
}
