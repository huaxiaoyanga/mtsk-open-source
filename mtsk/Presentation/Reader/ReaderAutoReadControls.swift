import SwiftUI

struct ReaderAutoReadControls: View {
    @ObservedObject var session: ReaderAutoReadSession
    let onStart: () -> Void

    var body: some View {
        if session.phase != .idle && !session.controlsCollapsed {
            HStack(spacing: 0) {
                switch session.phase {
                case .idle:
                    EmptyView()
                case .finished:
                    status("已读完")
                case .waitingForChapter:
                    ProgressView()
                        .controlSize(.small)
                        .padding(.leading, 12)
                    status("正在加载下一章")
                    control("暂停自动阅读", image: "pause.fill", id: "pause", action: session.pause)
                case .chapterFailed:
                    status("下一章加载失败")
                    control("重试下一章", image: "arrow.clockwise", id: "retry", action: onStart)
                case .running, .paused:
                    let paused = session.phase == .paused
                    control(paused ? "继续自动阅读" : "暂停自动阅读",
                            image: paused ? "play.fill" : "pause.fill",
                            id: paused ? "resume" : "pause",
                            action: paused ? onStart : session.pause)
                    control("减慢", image: "minus", id: "slower") {
                        session.adjustPace(by: -ReaderAutoReadPace.step)
                    }
                    .disabled(session.pace == ReaderAutoReadPace.range.lowerBound)
                    Text("\(session.pace)%")
                        .font(.footnote.monospacedDigit())
                        .accessibilityLabel("自适应速度")
                        .accessibilityValue("\(session.pace)%")
                        .accessibilityIdentifier("reader.autoRead.pace")
                    control("加快", image: "plus", id: "faster") {
                        session.adjustPace(by: ReaderAutoReadPace.step)
                    }
                    .disabled(session.pace == ReaderAutoReadPace.range.upperBound)
                }
                control("收起自动阅读控制栏", image: "chevron.down", id: "collapse", action: session.collapseControls)
                control("结束自动阅读", image: "xmark", id: "stop", action: session.end)
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 4)
            .background(.regularMaterial, in: Capsule())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("reader.autoRead.controls")
        }
    }

    private func status(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.footnote)
            .padding(.leading, 10)
    }

    private func control(_ title: LocalizedStringKey, image: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: image)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityIdentifier("reader.autoRead.\(id)")
    }
}
