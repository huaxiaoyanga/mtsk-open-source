import SwiftUI

struct ReaderChromeView<TopOverlay: View, BottomOverlay: View>: View {
    let barsHidden: Bool
    let isPanelPresented: Bool
    let topHeight: CGFloat
    let bottomHeight: CGFloat
    private let topOverlay: TopOverlay
    private let bottomOverlay: BottomOverlay

    init(
        barsHidden: Bool,
        isPanelPresented: Bool,
        topHeight: CGFloat,
        bottomHeight: CGFloat,
        @ViewBuilder topOverlay: () -> TopOverlay,
        @ViewBuilder bottomOverlay: () -> BottomOverlay
    ) {
        self.barsHidden = barsHidden
        self.isPanelPresented = isPanelPresented
        self.topHeight = topHeight
        self.bottomHeight = bottomHeight
        self.topOverlay = topOverlay()
        self.bottomOverlay = bottomOverlay()
    }

    var body: some View {
        let showTools = !barsHidden
        let topVisible = showTools && !isPanelPresented

        ZStack {
            topOverlay
                .frame(height: topHeight)
                .offset(y: topVisible ? 0 : -topHeight)
                .allowsHitTesting(topVisible)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            bottomOverlay
                .frame(height: bottomHeight)
                .offset(y: showTools ? 0 : bottomHeight)
                .allowsHitTesting(showTools)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .ignoresSafeArea()
    }
}
