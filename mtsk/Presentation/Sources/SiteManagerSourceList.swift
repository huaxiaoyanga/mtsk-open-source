import SwiftUI

struct SiteManagerSourceList<Content: View>: View {
    private let content: Content
    var sectionLabels: [String] = []
    var onSelectSection: ((String) -> Void)?
    var bottomPadding: CGFloat = 24

    init(
        sectionLabels: [String] = [],
        onSelectSection: ((String) -> Void)? = nil,
        bottomPadding: CGFloat = 24,
        @ViewBuilder content: () -> Content
    ) {
        self.sectionLabels = sectionLabels
        self.onSelectSection = onSelectSection
        self.bottomPadding = bottomPadding
        self.content = content()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .trailing) {
                ScrollView(.vertical, showsIndicators: true) {
                    content
                        .padding(.bottom, bottomPadding)
                        .padding(.trailing, sectionLabels.isEmpty ? 0 : 28)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if !sectionLabels.isEmpty {
                    SectionIndexBar(labels: sectionLabels) { label in
                        if let customHandler = onSelectSection {
                            customHandler(label)
                        } else {
                            let targetID = mapLabelToSectionID(label)
                            withAnimation(AppMotion.standard) {
                                proxy.scrollTo(targetID, anchor: .top)
                            }
                        }
                    }
                    .padding(.trailing, AppSpacing.xSmall)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func mapLabelToSectionID(_ label: String) -> String {
        switch label {
        case "Top": return "TOP"
        case "文": return "文本/小说"
        case "图": return "图片/漫画/壁纸"
        case "音": return "音频/音乐/听书"
        case "视": return "视频/电影/电视剧"
        default: return label
        }
    }
}

private struct SectionIndexBar: View {
    let labels: [String]
    let onSelect: ((String) -> Void)?

    var body: some View {
        VStack(spacing: 3) {
            ForEach(Array(labels.enumerated()), id: \.offset) { _, label in
                if label == "|" {
                    Text(label)
                        .appFont(size: 9, weight: .light)
                        .foregroundStyle(Color.secondary.opacity(0.5))
                        .frame(width: 22, height: 12)
                } else {
                    Button {
                        onSelect?(label)
                    } label: {
                        Text(label)
                            .appFont(size: label == "Top" ? 10.5 : 11.5, weight: .medium)
                            .foregroundStyle(Color.secondary)
                            .frame(width: 22, height: 16)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.vertical, AppSpacing.xSmall)
    }
}
