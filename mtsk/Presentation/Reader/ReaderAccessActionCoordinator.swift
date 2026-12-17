import SwiftUI

struct ReaderAccessActionCoordinator {
    let toggleChrome: () -> Void
    let previousPage: () -> Void
    let nextPage: () -> Void
}

extension View {
    func readerAccessibilityActions(_ coordinator: ReaderAccessActionCoordinator) -> some View {
        accessibilityAction(named: Text("显示或隐藏工具栏")) {
            coordinator.toggleChrome()
        }
        .accessibilityAction(named: Text("上一页")) {
            coordinator.previousPage()
        }
        .accessibilityAction(named: Text("下一页")) {
            coordinator.nextPage()
        }
    }
}
