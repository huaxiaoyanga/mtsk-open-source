//
//  SpeechSettingsEntry.swift
//  mtsk
//
//  统一语音服务设置入口 - 整合3处重复的TTS设置
//

import SwiftUI

/// 语音设置入口场景
enum SpeechSettingsContext {
    case readerToolbar       // 阅读页工具栏
    case audioPlayerModal    // 音频播放器浮层
    case listeningSetup      // 听书设置页
    
    var title: String {
        switch self {
        case .readerToolbar:
            return "语音服务设置"
        case .audioPlayerModal:
            return "调整语音"
        case .listeningSetup:
            return "语音引擎"
        }
    }
    
    var showsFullOptions: Bool {
        self != .audioPlayerModal  // 播放器内简化显示
    }
}

/// 统一的TTS设置按钮
struct SpeechSettingsButton: View {
    let context: SpeechSettingsContext
    @Binding var isPresented: Bool
    
    var body: some View {
        Button {
            AppHaptics.light()
            isPresented = true
        } label: {
            switch context {
            case .readerToolbar:
                Label("语音设置", systemImage: "waveform")
            case .audioPlayerModal:
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18))
            case .listeningSetup:
                HStack {
                    Text("语音引擎配置")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

/// TTS配置Sheet统一Modifier
struct SpeechSettingsSheet: ViewModifier {
    let context: SpeechSettingsContext
    @Binding var isPresented: Bool
    
    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isPresented) {
                CompatibleNavigationRoot {
                    TTSConfigSettingsView()
                }
            }
    }
}

extension View {
    /// 添加统一的语音设置功能
    func speechSettings(
        context: SpeechSettingsContext,
        isPresented: Binding<Bool>
    ) -> some View {
        modifier(SpeechSettingsSheet(context: context, isPresented: isPresented))
    }
}
