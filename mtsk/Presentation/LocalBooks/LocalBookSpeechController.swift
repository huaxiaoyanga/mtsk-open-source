import Combine
import Foundation

@MainActor
final class LocalBookSpeechController: ObservableObject {
    @Published var isPlayerPresented = false
    @Published var needsConfiguration = false
    @Published var errorMessage: String?
    @Published var positionChoice: ReadAloudPositionChoice?
    @Published var pendingCloudConsent: TTSProviderProfile?
    @Published private(set) var isStarting = false
    private var startTask: Task<Void, Never>?
    private var generation: UInt64 = 0
    private let activeProfile: @MainActor () -> TTSProviderProfile
    private let consent: CloudTTSConsentStore
    private var afterCloudConsent: (() -> Void)?
    private var cloudConsentApproved = false

    init(activeProfile: @escaping @MainActor () -> TTSProviderProfile = { TTSProfileStore.shared.activeProfile },
         consent: CloudTTSConsentStore = .shared) {
        self.activeProfile = activeProfile
        self.consent = consent
    }

    func start(book: LocalBook, currentChapter: Int, pdfPageCount: Int,
               transform: ReadAloudTextTransform,
               repository: any ReadAloudProgressRepositoryProtocol,
               fromCurrentChapter: Bool = false, currentTextOffset: Int = 0,
               currentPageLength: Int = 1, checkPositionConflict: Bool = true) {
        cancelPendingStart()
        errorMessage = nil
        let profile = activeProfile()
        guard consent.isGranted(for: profile) else {
            pendingCloudConsent = profile
            afterCloudConsent = { [weak self] in
                self?.start(book: book, currentChapter: currentChapter, pdfPageCount: pdfPageCount,
                    transform: transform, repository: repository, fromCurrentChapter: fromCurrentChapter,
                    currentTextOffset: currentTextOffset, currentPageLength: currentPageLength,
                    checkPositionConflict: checkPositionConflict)
            }
            return
        }
        let ticket = generation
        isStarting = true
        startTask = Task { [weak self] in
            guard let self else { return }
            defer { if ticket == self.generation { self.isStarting = false } }
            do {
                let session = ReadAloudSessionStore.shared
                var plan = fromCurrentChapter
                    ? ReadAloudStartPlan(decision: .fromCurrentLocation, resume: nil)
                    : try await ReadAloudStartResolver.plan(currentBookID: LocalBookReadAloudSource.bookID(for: book),
                                                          session: session, repository: repository)
                try Task.checkCancellation()
                guard ticket == self.generation else { return }
                let candidateResume = plan.resume ?? (plan.decision == .resumePaused ? session.currentResumeProgress : nil)
                if checkPositionConflict, plan.decision == .resumeStored || plan.decision == .resumePaused,
                   let resume = candidateResume,
                   ReadAloudReadingPosition.needsChoice(listeningChapter: resume.chapterIndex,
                       listeningOffset: resume.textOffset, readingChapter: currentChapter,
                       readingOffset: currentTextOffset, pageLength: currentPageLength) {
                    switch ReadAloudPositionPreference.current {
                    case .ask:
                        self.positionChoice = ReadAloudPositionChoice(resume: resume,
                            listenTitle: resume.chapterTitle,
                            readingTitle: book.chapters.indices.contains(currentChapter)
                                ? book.chapters[currentChapter].title : "第 \(currentChapter + 1) 页")
                        return
                    case .lastListened:
                        break
                    case .currentReading:
                        plan = ReadAloudStartPlan(decision: .fromCurrentLocation, resume: nil)
                    }
                }
                if plan.decision == .none || plan.decision == .resumePaused {
                    if plan.decision == .resumePaused { session.resume() }
                } else {
                    guard self.activeProfile().isCredentialConfigurationComplete else {
                        self.needsConfiguration = true
                        return
                    }
                    let source = LocalBookReadAloudSource.make(book: book, pdfPageCount: pdfPageCount, transform: transform)
                    let resume = plan.resume.flatMap { source.resolveResumeDescriptor(for: $0) }
                    guard let target = resume ?? source.chapters.first(where: { $0.index == currentChapter }) ?? source.chapters.first else {
                        throw LocalBookImportError.invalid("本书暂无可朗读的章节，请等待书籍加载完成。")
                    }
                    session.startFromSource(context: source.context, source: source,
                                            startChapterIndex: target.index, initialTitle: target.title,
                                            startUTF16Offset: resume == nil ? currentTextOffset : plan.resume?.textOffset,
                                            resumeAnchor: resume == nil ? nil : plan.resume?.anchorText,
                                            resumeAnchorPrefix: resume == nil ? nil : plan.resume?.anchorPrefix,
                                            resumeChapterLength: resume == nil ? nil : plan.resume?.chapterLength)
                }
                self.isPlayerPresented = true
            } catch is CancellationError {
                // Closing the reader invalidates pending startup, not established playback.
            } catch {
                guard ticket == self.generation else { return }
                self.errorMessage = "启动听书失败：\(error.localizedDescription)"
            }
        }
    }

    func approveCloudConsent() {
        guard let profile = pendingCloudConsent, consent.isGranted(for: profile) else { return }
        cloudConsentApproved = true
    }

    /// 等授权页关闭后再启动播放器，拒绝/下滑关闭不会启动任何朗读任务。
    func cloudConsentPresentationDidDismiss() {
        let action = afterCloudConsent
        let approved = cloudConsentApproved
        afterCloudConsent = nil
        cloudConsentApproved = false
        pendingCloudConsent = nil
        if approved { action?() }
    }

    func cancelPendingStart() {
        afterCloudConsent = nil
        cloudConsentApproved = false
        pendingCloudConsent = nil
        positionChoice = nil
        generation &+= 1
        startTask?.cancel()
        startTask = nil
        isStarting = false
    }
}
