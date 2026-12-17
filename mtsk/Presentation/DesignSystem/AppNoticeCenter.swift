import Combine
import Foundation

/// Single-slot notice outlet: at most one transient notice is ever visible,
/// newer ones queue behind it, and every timer is bound to its notice ID so
/// a stale timer can never clear (or leak into) newer UI.
@MainActor
final class AppNoticeCenter: ObservableObject {
    struct QueuedNotice: Identifiable, Equatable {
        let id: UUID
        let notice: AppNotice
        let duration: TimeInterval
    }

    @Published private(set) var current: QueuedNotice?

    private var queue: [QueuedNotice] = []
    private var dismissTask: Task<Void, Never>?

    /// Shows a notice now, or queues it behind the visible one.
    func show(_ notice: AppNotice, duration: TimeInterval = 2.5) {
        let queued = QueuedNotice(id: UUID(), notice: notice, duration: duration)
        if current == nil {
            present(queued)
        } else {
            queue.append(queued)
        }
    }

    /// Dismisses one notice (tap-away). Only the matching ID is affected.
    func dismiss(id: UUID) {
        queue.removeAll { $0.id == id }
        if current?.id == id {
            advance()
        }
    }

    func dismissCurrent() {
        guard let current else { return }
        dismiss(id: current.id)
    }

    func clearAll() {
        queue.removeAll()
        dismissTask?.cancel()
        dismissTask = nil
        current = nil
    }

    private func present(_ queued: QueuedNotice) {
        dismissTask?.cancel()
        current = queued
        dismissTask = Task { [weak self, id = queued.id, duration = queued.duration] in
            try? await Task.sleep(nanoseconds: UInt64(max(duration, 0.1) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.current?.id == id else { return }
                self.advance()
            }
        }
    }

    private func advance() {
        dismissTask?.cancel()
        dismissTask = nil
        if queue.isEmpty {
            current = nil
        } else {
            present(queue.removeFirst())
        }
    }
}
