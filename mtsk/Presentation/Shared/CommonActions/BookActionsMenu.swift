//
//  BookActionsMenu.swift
//  mtsk
//
//  统一书籍操作菜单 - 整合编辑、删除、分享等重复操作
//

import SwiftUI

/// 书籍操作上下文
struct BookActionContext {
    let bookID: String
    let bookName: String
    let isLocal: Bool
    let canEdit: Bool
    let canDelete: Bool
    let canShare: Bool
    
    init(
        bookID: String,
        bookName: String,
        isLocal: Bool = false,
        canEdit: Bool = true,
        canDelete: Bool = true,
        canShare: Bool = true
    ) {
        self.bookID = bookID
        self.bookName = bookName
        self.isLocal = isLocal
        self.canEdit = canEdit
        self.canDelete = canDelete
        self.canShare = canShare
    }
}

/// 书籍操作结果
enum BookAction {
    case edit
    case delete
    case share
    case moveToGroup(String)
    case coverPicker
    case sourceSwitch
    case viewDetail
}

/// 统一的书籍操作菜单
struct BookActionsMenu: View {
    let context: BookActionContext
    let onAction: (BookAction) -> Void
    
    var body: some View {
        Group {
            if context.canEdit {
                Button {
                    onAction(.edit)
                } label: {
                    Label("编辑书籍", systemImage: "pencil")
                }
            }
            
            if !context.isLocal {
                Button {
                    onAction(.coverPicker)
                } label: {
                    Label("换封面", systemImage: "photo")
                }
                
                Button {
                    onAction(.sourceSwitch)
                } label: {
                    Label("换源", systemImage: "arrow.triangle.2.circlepath")
                }
                
                Button {
                    onAction(.viewDetail)
                } label: {
                    Label("详情", systemImage: "info.circle")
                }
            }
            
            if context.canShare {
                Button {
                    onAction(.share)
                } label: {
                    Label("分享", systemImage: "square.and.arrow.up")
                }
            }
            
            Divider()
            
            if context.canDelete {
                Button(role: .destructive) {
                    onAction(.delete)
                } label: {
                    Label("删除", systemImage: "trash")
                }
            }
        }
    }
}

/// 统一的删除确认Alert
struct BookDeleteConfirmation: ViewModifier {
    let bookName: String
    @Binding var isPresented: Bool
    let onConfirm: () -> Void
    
    func body(content: Content) -> some View {
        content
            .alert("删除书籍", isPresented: $isPresented) {
                Button("取消", role: .cancel) {}
                Button("删除", role: .destructive) {
                    onConfirm()
                }
            } message: {
                Text("确定删除《\(bookName)》吗？此操作不可撤销。")
            }
    }
}

extension View {
    /// 添加书籍删除确认弹窗
    func bookDeleteConfirmation(
        bookName: String,
        isPresented: Binding<Bool>,
        onConfirm: @escaping () -> Void
    ) -> some View {
        modifier(BookDeleteConfirmation(
            bookName: bookName,
            isPresented: isPresented,
            onConfirm: onConfirm
        ))
    }
}

/// 书籍编辑器统一组件
struct BookEditorSheet: View {
    let bookID: String
    let isLocal: Bool
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: BookEditorViewModel
    
    init(bookID: String, isLocal: Bool) {
        self.bookID = bookID
        self.isLocal = isLocal
        _viewModel = StateObject(wrappedValue: BookEditorViewModel(
            bookID: bookID,
            isLocal: isLocal
        ))
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section("基本信息") {
                    TextField("书名", text: $viewModel.name)
                    TextField("作者", text: $viewModel.author)
                }
                
                Section("分类") {
                    Picker("类型", selection: $viewModel.category) {
                        ForEach(viewModel.availableCategories, id: \.self) { category in
                            Text(category).tag(category)
                        }
                    }
                }
                
                if !isLocal {
                    Section("同步") {
                        Toggle("自动更新章节", isOn: $viewModel.autoUpdate)
                    }
                }
            }
            .navigationTitle("编辑书籍")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        viewModel.save()
                        dismiss()
                    }
                    .disabled(!viewModel.hasChanges)
                }
            }
        }
    }
}

/// 书籍编辑器ViewModel（占位实现）
@MainActor
class BookEditorViewModel: ObservableObject {
    @Published var name = ""
    @Published var author = ""
    @Published var category = ""
    @Published var autoUpdate = true
    @Published var hasChanges = false
    
    let availableCategories = ["玄幻", "武侠", "都市", "历史", "科幻", "其他"]
    
    init(bookID: String, isLocal: Bool) {
        // TODO: 从数据源加载书籍信息
    }
    
    func save() {
        // TODO: 保存更改
    }
}
