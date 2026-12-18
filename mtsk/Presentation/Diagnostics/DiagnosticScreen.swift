import SwiftUI
import Foundation

/// 白屏排查专用：不加载 RootView，把所有关键状态直接画在屏幕上。
/// 白屏时进不去设置、导不出日志，这一页能让截图直接提供证据。
final class DiagRouter: ObservableObject {
    /// UI 测试（冒烟）时必须走正式界面，否则测试断言全挂。
    @Published var showDiagnostics: Bool = {
        let args = ProcessInfo.processInfo.arguments
        return !args.contains("-ui-testing")
            && args.firstIndex(of: "-ui-test-home-dock") == nil
            && ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
    }()
    static let shared = DiagRouter()
}

struct DiagnosticScreen: View {
    @ObservedObject private var router = DiagRouter.shared

    private var osVersion: String {
        ProcessInfo.processInfo.operatingSystemVersionString
    }

    private var bundleID: String {
        Bundle.main.bundleIdentifier ?? "(nil)"
    }

    private var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    }

    private var defaultsRows: [(String, String)] {
        let domain = UserDefaults.standard.persistentDomain(forName: bundleID) ?? [:]
        return domain.keys.sorted().map { key in
            let v = domain[key]
            return (key, v.map { String(describing: $0) } ?? "(nil)")
        }
    }

    private var dbRows: [(String, String)] {
        guard let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first else { return [] }
        let dir = base.appendingPathComponent("mtsk", isDirectory: true)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else {
            return [("(mtsk 目录不存在)", dir.path)]
        }
        return names.compactMap { name in
            let attrs = try? FileManager.default.attributesOfItem(
                atPath: dir.appendingPathComponent(name).path
            )
            let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
            return (name, "\(size) bytes")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    Divider()
                    keyStateSection
                    Divider()
                    actionSection
                    Divider()
                    defaultsSection
                    Divider()
                    dbSection
                }
                .padding(16)
            }
            .navigationTitle("诊断")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("红笺 · 白屏诊断").font(.title2.bold())
            Text("iOS \(osVersion)  |  build \(buildNumber)").font(.footnote.monospaced())
            Text(bundleID).font(.caption2.monospaced()).foregroundStyle(.secondary)
            Text("这一页能显示，说明 SwiftUI/窗口正常；白屏出在下面的正式界面。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var keyStateSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("关键状态").font(.headline)
            row("homeDock 旧key raw", "\(UserDefaults.standard.integer(forKey: "ui.homeDock.mode"))")
            row("homeDock v2 key raw", "\(UserDefaults.standard.integer(forKey: HomeDockSettings.modeKey))")
            row("homeDock 默认", "\(HomeDockSettings.defaultMode.rawValue)")
            row("homeDock 当前生效", "\(HomeDockSettings.isEnabled(mode: HomeDockSettings.mode(fromRaw: UserDefaults.standard.integer(forKey: HomeDockSettings.modeKey))))")
            row("系统支持新界面", "\(HomeDockSettings.systemSupportsNewUI)")
            row("液态玻璃 raw", "\(UserDefaults.standard.integer(forKey: LiquidGlassSettings.modeKey))")
            row("主题 skin", UserDefaults.standard.string(forKey: "app.skin") ?? "(未设置/默认)")
        }
    }

    private var actionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("测试入口").font(.headline)
            Button {
                router.showDiagnostics = false
            } label: {
                Text("① 进入正式界面（看是否白屏）").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button {
                UserDefaults.standard.set(HomeDockMode.off.rawValue, forKey: "ui.homeDock.mode")
                UserDefaults.standard.set(HomeDockMode.off.rawValue, forKey: HomeDockSettings.modeKey)
                UserDefaults.standard.set(LiquidGlassMode.off.rawValue, forKey: LiquidGlassSettings.modeKey)
                UserDefaults.standard.synchronize()
                router.showDiagnostics = false
            } label: {
                Text("② 关闭所有新界面/玻璃后进入").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private var defaultsSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("全部 UserDefaults（\(defaultsRows.count) 项）").font(.headline)
            ForEach(defaultsRows, id: \.0) { key, value in
                HStack(alignment: .top) {
                    Text(key).font(.caption2.monospaced()).frame(width: 190, alignment: .leading)
                    Text(value).font(.caption2.monospaced()).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var dbSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("数据库文件").font(.headline)
            ForEach(dbRows, id: \.0) { name, size in
                HStack {
                    Text(name).font(.caption2.monospaced())
                    Spacer()
                    Text(size).font(.caption2.monospaced()).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(.caption.monospaced()).frame(width: 190, alignment: .leading)
            Text(value).font(.caption.monospaced.bold())
        }
    }
}
