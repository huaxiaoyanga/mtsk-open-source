import SwiftUI

struct BlackHoleAppearanceSettings: View {
    @AppStorage(BlackHoleAppearance.defaultsKey) private var appearance = BlackHoleAppearance.system.rawValue
    @AppStorage("reader.theme.index") private var readerThemeIndex = 0

    var body: some View {
        Picker("黑洞明暗", selection: $appearance) {
            ForEach(BlackHoleAppearance.allCases) { mode in
                Text(mode.title).tag(mode.rawValue)
            }
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("blackhole.appearance")
        .accessibilityValue(BlackHoleAppearance.stored(appearance).title)
        Menu {
            readerPaletteOption("暖纸", index: ReaderThemeOption.blackHoleDayIndex)
            readerPaletteOption("深夜", index: ReaderThemeOption.blackHoleNightIndex)
        } label: {
            HStack {
                Text("黑洞正文配色")
                Spacer()
                if let preset = ReaderThemeOption.presets.first(where: { $0.storageIndex == readerThemeIndex }) {
                    Text(String(localized: String.LocalizationValue(preset.title)))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityIdentifier("blackhole.readerPalette")
    }

    private func readerPaletteOption(_ title: LocalizedStringKey, index: Int) -> some View {
        Button {
            readerThemeIndex = index
        } label: {
            if readerThemeIndex == index {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }
}
