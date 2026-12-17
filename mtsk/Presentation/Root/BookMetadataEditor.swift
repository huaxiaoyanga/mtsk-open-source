import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct BookMetadataEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var coverData: Data?
    @State private var removeCustomCover = false
    @State private var pickingPhoto = false
    @State private var importingFile = false
    @State private var pickingRemoteCover = false
    @State private var busy = false
    @State private var message: String?
    let sourceID: String
    let localCoverPath: String?
    let coverURL: String?
    let author: String?
    let sourceType: String?
    let searchBookCoversUseCase: SearchBookCoversUseCase?
    let onSave: @MainActor (String, Data?, Bool) async throws -> Void

    init(
        title: String,
        localCoverPath: String?,
        coverURL: String? = nil,
        sourceID: String = "",
        author: String? = nil,
        sourceType: String? = nil,
        searchBookCoversUseCase: SearchBookCoversUseCase? = nil,
        onSave: @escaping @MainActor (String, Data?, Bool) async throws -> Void
    ) {
        _title = State(initialValue: title)
        self.sourceID = sourceID
        self.localCoverPath = localCoverPath
        self.coverURL = coverURL
        self.author = author
        self.sourceType = sourceType
        self.searchBookCoversUseCase = searchBookCoversUseCase
        self.onSave = onSave
    }

    var body: some View {
        CompatibleNavigationRoot {
            Form {
                Section("书名") {
                    TextField("书名", text: $title)
                        .accessibilityIdentifier("bookshelf.editor.title")
                }
                Section("封面") {
                    if let coverData, let image = UIImage(data: coverData) {
                        Image(uiImage: image).resizable().scaledToFit().frame(height: 160)
                    } else if !removeCustomCover {
                        AppBookCoverView(
                            sourceID: sourceID,
                            coverURL: coverURL,
                            localPath: localCoverPath,
                            title: title,
                            kind: .text,
                            preset: .custom(width: 100, height: 140, cornerRadius: 4)
                        )
                    }
                    if searchBookCoversUseCase != nil {
                        Button("从其他书源获取封面") { pickingRemoteCover = true }
                            .accessibilityIdentifier("bookshelf.editor.remoteCover")
                    }
                    Button("从照片选择") { pickingPhoto = true }
                        .accessibilityIdentifier("bookshelf.editor.photo")
                    Button("从文件选择图片") { importingFile = true }
                        .accessibilityIdentifier("bookshelf.editor.file")
                    Button("恢复原封面") { coverData = nil; removeCustomCover = true }
                        .accessibilityIdentifier("bookshelf.editor.resetCover")
                    if removeCustomCover { Text("保存后恢复原封面").font(.footnote).foregroundStyle(.secondary) }
                }
                if let message { Text(message).foregroundStyle(.red) }
                if busy { ProgressView("正在处理…") }
            }
            .disabled(busy)
            .inkScrollBackground()
            .navigationTitle("编辑书籍")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.disabled(busy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        busy = true
                        Task { @MainActor in
                            defer { busy = false }
                            do { try await onSave(title, coverData, removeCustomCover); dismiss() }
                            catch { message = error.localizedDescription }
                        }
                    }
                    .disabled(busy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("bookshelf.editor.save")
                }
            }
        }
        .interactiveDismissDisabled(busy)
        .sheet(isPresented: $pickingPhoto) {
            BookCoverPhotoPicker { result in
                pickingPhoto = false
                if let result { acceptImage(result) }
            }
        }
#if canImport(UIKit)
        .sheet(isPresented: $pickingRemoteCover) {
            if let searchBookCoversUseCase {
                SourceCoverPickerSheet(
                    initialTitle: title,
                    author: author,
                    currentSourceID: sourceID,
                    currentCoverURL: coverURL,
                    preferredSourceType: sourceType,
                    useCase: searchBookCoversUseCase
                ) { data in
                    coverData = data
                    removeCustomCover = false
                    message = nil
                }
            }
        }
#endif
        .fileImporter(isPresented: $importingFile, allowedContentTypes: [.image]) { result in
            switch result {
            case .success(let url):
                busy = true
                Task { @MainActor in
                    let result = await Task.detached(priority: .utility) {
                        Result { try BookCoverPhotoPicker.read(url) }
                    }.value
                    busy = false
                    acceptImage(result)
                }
            case .failure(let error): message = error.localizedDescription
            }
        }
    }

    private func acceptImage(_ result: Result<Data, Error>) {
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let data = try result.get()
                coverData = try await Task.detached(priority: .utility) { try BookCoverImage.prepare(data) }.value
                removeCustomCover = false
                message = nil
            } catch { message = error.localizedDescription }
        }
    }
}

private struct BookCoverPhotoPicker: UIViewControllerRepresentable {
    let onSelection: @MainActor (Result<Data, Error>?) -> Void

    nonisolated static func read(_ url: URL) throws -> Data {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= 20 * 1024 * 1024 else { throw LocalBookImportError.invalid(String(localized: "请选择 20 MB 以内的封面图片。")) }
        return try Data(contentsOf: url)
    }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onSelection) }
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let onSelection: @MainActor (Result<Data, Error>?) -> Void
        init(_ onSelection: @escaping @MainActor (Result<Data, Error>?) -> Void) { self.onSelection = onSelection }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            guard let provider = results.first?.itemProvider else {
                Task { @MainActor in onSelection(nil) }; return
            }
            provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, error in
                let result = Result<Data, Error> {
                    if let error { throw error }
                    guard let url else { throw LocalBookImportError.invalid(String(localized: "无法读取封面图片。")) }
                    return try BookCoverPhotoPicker.read(url)
                }
                Task { @MainActor in self.onSelection(result) }
            }
        }
    }
}
