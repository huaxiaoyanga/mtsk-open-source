import SwiftUI
import Combine

private struct BlackHoleAnimationEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var blackHoleAnimationEnabled: Bool {
        get { self[BlackHoleAnimationEnabledKey.self] }
        set { self[BlackHoleAnimationEnabledKey.self] = newValue }
    }
}

enum BlackHoleMotionPolicy {
    static func shouldAnimate(enabled: Bool, visible: Bool, active: Bool,
                              reduceMotion: Bool, lowPower: Bool) -> Bool {
        enabled && visible && active && !reduceMotion && !lowPower
    }
}

/// The disk, its poster and the scroll fade share the same artwork coordinates.
struct BlackHoleShelfBackdrop: View {
    let scrollOffset: CGFloat
    let sceneHeight: CGFloat
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.blackHoleAnimationEnabled) private var enabled
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var allowsMotion: Bool {
        BlackHoleMotionPolicy.shouldAnimate(enabled: enabled, visible: true, active: scenePhase == .active,
            reduceMotion: reduceMotion, lowPower: lowPower)
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let height = min(sceneHeight + 100, size.height)
            let progress = min(max((scrollOffset - 10) / max(sceneHeight * 1.55, 150), 0), 1)
            let opacity = 1 - progress * progress * (3 - 2 * progress)
            if height > 0, size.width > 0, opacity > 0 {
                panorama(width: size.width, height: height)
                    .offset(y: reduceMotion || lowPower ? 0 : min(max(-scrollOffset * 0.22, -52), 9))
                    .opacity(opacity)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .clipped()
            }
        }
        .onAppear { lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func panorama(width: CGFloat, height: CGFloat) -> some View {
        let dark = colorScheme == .dark
        let artWidth = min(width * 1.58, 656) * min(max(sceneHeight / 136, 0.76), 1)

        return ZStack(alignment: .top) {
            InkPaper.canvas
            Image(decorative: dark ? "BlackHolePanoramaNight" : "BlackHolePanoramaDay")
                .resizable()
                .frame(width: artWidth, height: artWidth * 247 / 941)
                .overlay {
                    if let url = BlackHoleDiskPlayback.movieURL(dark: dark) {
                        BlackHoleDiskPlayback(url: url, playing: allowsMotion)
                            .id(url)
                    }
                }
                .mask(LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.16),
                    .init(color: .black, location: 0.80),
                    .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom))
                .mask(LinearGradient(stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.14),
                    .init(color: .black, location: 0.86),
                    .init(color: .clear, location: 1)
                ], startPoint: .leading, endPoint: .trailing))
                .blendMode(dark ? .normal : .multiply)
                .offset(y: -6)
        }
        .frame(width: width, height: height)
        .clipped()
        .compositingGroup()
        .mask(LinearGradient(stops: [
            .init(color: .black, location: 0),
            .init(color: .black, location: 0.59),
            .init(color: .black.opacity(0.38), location: 0.80),
            .init(color: .clear, location: 1)
        ], startPoint: .top, endPoint: .bottom))
    }
}

struct BlackHoleOrbitPicker: View {
    private static let positions: [UnitPoint] = [
        .init(x: 0.30, y: 0.81), .init(x: 0.16, y: 0.47),
        .init(x: 0.70, y: 0.73), .init(x: 0.86, y: 0.32)
    ]

    let books: [BlackHoleShelfBook]
    let selectedID: BlackHoleShelfBook.ID?
    let height: CGFloat
    let onSelect: (BlackHoleShelfBook.ID) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let orbitWidth = min(geometry.size.width, 414)
            let leading = (geometry.size.width - orbitWidth) / 2
            ForEach(Array(books.prefix(Self.positions.count).enumerated()), id: \.element.id) { index, book in
                let position = Self.positions[index]
                let selected = selectedID == book.id
                Button { onSelect(book.id) } label: {
                    Image(systemName: "book")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(selected ? BlackHoleStyle.buttonText : InkPaper.accent)
                        .frame(width: 29, height: 29)
                        .background(Circle().fill(selected ? InkPaper.accent : InkPaper.surface))
                        .overlay(Circle().strokeBorder(InkPaper.accent.opacity(0.62), lineWidth: 1))
                        .shadow(color: InkPaper.accent.opacity(selected ? 0.48 : 0.24), radius: selected ? 9 : 5)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppPressableButtonStyle())
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: selected)
                .accessibilityLabel(book.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("bookshelf.star.\(book.id.key)")
                .position(x: leading + orbitWidth * position.x, y: height * position.y)
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("星环速选")
        .accessibilityHidden(books.isEmpty)
    }
}

struct BlackHoleFocusRing: View {
    let visible: Bool
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(InkPaper.accent, lineWidth: 1.5)
            .opacity(visible ? 1 : 0)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: visible)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
