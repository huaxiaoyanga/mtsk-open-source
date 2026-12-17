import Foundation

/// A TXT catalogue is derived from the original in bounded blocks. Chapters
/// keep their own identity and refer to UTF-8 ranges in one file per revision.
struct LocalTXTChapterCatalog {
    static let defaultPattern = "^[\\t 　]*(第.{1,16}[章节回卷部]|Chapter[\\t ]+\\d+).{0,50}$"
    static let maximumChapterBytes = 512 * 1_024
    private static let chapterUnits = 16_000
    private static let maximumChapters = 100_000

    struct ReadingAnchor {
        let line: String
        let prefix: String?
        let expectedOffset: Int
    }

    let chapters: [LocalBook.Chapter]
    let sourceUTF16Length: Int
    let restoredAnchorOffset: Int?

    static func build(from original: URL, writingTo directory: URL? = nil, subdirectory: String = "",
                      pattern: String = defaultPattern, replacement: String = "",
                      requireMatches: Bool = false, readingAnchor: ReadingAnchor? = nil) throws -> Self {
        guard !pattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, pattern.utf16.count <= 1024 else {
            throw LocalBookImportError.invalid("请输入不超过 1024 字符的章节标题正则表达式。")
        }
        guard replacement.utf16.count <= 1024 else {
            throw LocalBookImportError.invalid("章节标题替换需不超过 1024 字符。")
        }
        let heading: NSRegularExpression
        do { heading = try NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) }
        catch { throw LocalBookImportError.invalid("章节规则无效：\(error.localizedDescription)") }

        let source = try FileHandle(forReadingFrom: original)
        defer { try? source.close() }
        let isSmallFile = try source.seekToEnd() <= 64 * 1_024
        try source.seek(toOffset: 0)
        let sample = try source.read(upToCount: 64 * 1_024) ?? Data()
        let resources = directory.map {
            $0.appendingPathComponent("contents", isDirectory: true).appendingPathComponent(subdirectory, isDirectory: true)
        }
        if let resources {
            try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        }

        func read(using encoding: TextInput?) throws -> Self {
            var output: FileHandle?
            if let resources {
                let url = resources.appendingPathComponent(LocalBookFiles.txtChapterStorageName)
                try Data().write(to: url, options: .atomic)
                output = try FileHandle(forWritingTo: url)
            }
            defer { try? output?.close() }
            var writer = ChapterWriter(heading: heading, replacement: replacement, subdirectory: subdirectory,
                                       isDefaultPattern: pattern == defaultPattern, output: output, readingAnchor: readingAnchor)
            if let encoding {
                try encoding.read(source) { text in try writer.append(text) }
            } else {
                try writer.append(LocalTextEncodingDecoder.decodeText(sample))
            }
            let catalog = try writer.finish(requireMatches: requireMatches)
            try output?.close()
            output = nil
            return catalog
        }

        if isSmallFile { return try read(using: nil) }
        let input = try TextInput.detect(sample)
        do {
            return try read(using: input)
        } catch let failure as TextInput.DecodingFailure {
            // A legacy file can start with more than a sample of ASCII. Retry
            // from byte zero once, using the first block that ruled out UTF-8.
            guard input.bomBytes == 0, input.encoding == .utf8,
                  let encoding = LocalTextEncodingDecoder.guessLegacyStreamEncoding(failure.sample) else {
                throw LocalTextEncodingDecoder.invalidTextError
            }
            do { return try read(using: TextInput(encoding: encoding, bomBytes: 0)) }
            catch is TextInput.DecodingFailure { throw LocalTextEncodingDecoder.invalidTextError }
        }
    }

    private struct TextInput {
        struct DecodingFailure: Error {
            let sample: Data
        }

        let encoding: String.Encoding
        let bomBytes: Int

        static func detect(_ data: Data) throws -> Self {
            if data.starts(with: [0xFF, 0xFE, 0, 0]) { return .init(encoding: .utf32LittleEndian, bomBytes: 4) }
            if data.starts(with: [0, 0, 0xFE, 0xFF]) { return .init(encoding: .utf32BigEndian, bomBytes: 4) }
            if data.starts(with: [0xFF, 0xFE]) { return .init(encoding: .utf16LittleEndian, bomBytes: 2) }
            if data.starts(with: [0xFE, 0xFF]) { return .init(encoding: .utf16BigEndian, bomBytes: 2) }
            if data.starts(with: [0xEF, 0xBB, 0xBF]) { return .init(encoding: .utf8, bomBytes: 3) }
            if !data.isEmpty, !data.contains(0), decodeBlock(data, as: .utf8) != nil {
                return .init(encoding: .utf8, bomBytes: 0)
            }
            if data.contains(0) {
                for trim in 0...min(3, data.count - 1) {
                    guard let result = LocalTextEncodingDecoder.decode(data.dropLast(trim)),
                          let encoding = LocalTextEncodingDecoder.encodingForStream(named: result.encodingName) else { continue }
                    return .init(encoding: encoding, bomBytes: 0)
                }
            } else if let encoding = LocalTextEncodingDecoder.guessLegacyStreamEncoding(data) {
                return .init(encoding: encoding, bomBytes: 0)
            }
            throw LocalTextEncodingDecoder.invalidTextError
        }

        private static func decodeBlock(_ bytes: Data, as encoding: String.Encoding) -> (String, Int)? {
            // Every supported encoding uses at most four bytes per scalar.
            // Retain a possible unfinished scalar for the next disk read.
            for remainder in 0...min(3, bytes.count) {
                if let text = String(data: bytes.dropLast(remainder), encoding: encoding) {
                    return (text, remainder)
                }
            }
            return nil
        }

        func read(_ source: FileHandle, append: (String) throws -> Void) throws {
            try source.seek(toOffset: UInt64(bomBytes))
            var remainder = Data()
            while try autoreleasepool(invoking: {
                try Task.checkCancellation()
                guard let block = try source.read(upToCount: 128 * 1_024), !block.isEmpty else { return false }
                remainder.append(block)
                guard let (text, tailBytes) = Self.decodeBlock(remainder, as: encoding), !text.utf8.contains(0) else {
                    throw DecodingFailure(sample: remainder)
                }
                try append(text)
                remainder = Data(remainder.suffix(tailBytes))
                return true
            }) {
                // One pool per read bounds temporary NSString and NSData objects.
            }
            guard remainder.isEmpty else { throw DecodingFailure(sample: remainder) }
        }
    }

    private struct ChapterWriter {
        let heading: NSRegularExpression
        let replacement: String
        let subdirectory: String
        let isDefaultPattern: Bool
        let output: FileHandle?
        let readingAnchor: ReadingAnchor?
        private(set) var chapters: [LocalBook.Chapter] = []
        private var packedOffset: UInt64 = 0
        private var packedBuffer = Data()
        private var position = 0
        private var chapterStart = 0
        private var pendingLine = ""
        private var ongoingLongLine = false
        private var skipLineFeed = false
        private var matched = false
        private var title = "正文"
        private var paragraphs: [String] = []
        private var bodyUnits = 0
        private var bestAnchor: (offset: Int, confident: Bool)?

        private static let lineSeparators = CharacterSet(charactersIn: "\r\n")

        init(heading: NSRegularExpression, replacement: String, subdirectory: String, isDefaultPattern: Bool,
             output: FileHandle?, readingAnchor: ReadingAnchor?) {
            self.heading = heading
            self.replacement = replacement
            self.subdirectory = subdirectory
            self.isDefaultPattern = isDefaultPattern
            self.output = output
            self.readingAnchor = readingAnchor
        }

        mutating func append(_ text: String) throws {
            let buffer = text as NSString
            let length = buffer.length
            var start = 0
            while start < length {
                if skipLineFeed {
                    skipLineFeed = false
                    if buffer.character(at: start) == 10 { start += 1; continue }
                }
                let remaining = NSRange(location: start, length: length - start)
                let end = buffer.rangeOfCharacter(from: Self.lineSeparators, options: [], range: remaining).location
                let lineEnd = end == NSNotFound ? length : end
                pendingLine += buffer.substring(with: NSRange(location: start, length: lineEnd - start))
                if end == NSNotFound {
                    if pendingLine.utf16.count >= LocalTXTChapterCatalog.chapterUnits * 2 {
                        try appendPendingLine(endsWithSeparator: false, incomplete: true)
                    }
                    break
                }
                try appendPendingLine(endsWithSeparator: true, incomplete: false)
                skipLineFeed = buffer.character(at: end) == 13
                start = end + 1
            }
        }

        mutating func finish(requireMatches: Bool) throws -> LocalTXTChapterCatalog {
            try appendPendingLine(endsWithSeparator: false, incomplete: false)
            try flush()
            guard !requireMatches || matched else { throw LocalBookImportError.invalid("未匹配到章节标题，请调整规则后预览。") }
            guard !chapters.isEmpty else { throw LocalBookImportError.invalid("TXT 没有可阅读的正文。") }
            try flushPackedBuffer()
            return .init(chapters: chapters, sourceUTF16Length: position, restoredAnchorOffset: bestAnchor?.offset)
        }

        private mutating func appendPendingLine(endsWithSeparator: Bool, incomplete: Bool) throws {
            let line = pendingLine
            pendingLine = ""
            let raw = line as NSString
            let lineStart = position
            position += raw.length + (endsWithSeparator ? 1 : 0)
            recordAnchor(in: line, startingAt: lineStart)
            let mayBeHeading = !ongoingLongLine && !incomplete && raw.length <= 256
            ongoingLongLine = incomplete
            if mayBeHeading, let value = try headingTitle(for: line) {
                matched = true
                try flush()
                chapterStart = lineStart
                title = value
                return
            }
            guard line.unicodeScalars.contains(where: { !CharacterSet.whitespaces.contains($0) }) else { return }
            if bodyUnits > LocalTXTChapterCatalog.chapterUnits { try startContinuation(at: lineStart) }

            var start = 0
            while start < raw.length {
                var end = min(start + LocalTXTChapterCatalog.chapterUnits, raw.length)
                if end < raw.length, (0xDC00...0xDFFF).contains(raw.character(at: end)) { end -= 1 }
                paragraphs.append(raw.substring(with: NSRange(location: start, length: end - start)))
                bodyUnits += end - start
                start = end
                if start < raw.length { try startContinuation(at: lineStart + start) }
            }
            if incomplete { try startContinuation(at: position) }
        }

        private mutating func recordAnchor(in line: String, startingAt start: Int) {
            guard let readingAnchor, !readingAnchor.line.isEmpty, line.contains(readingAnchor.line) else { return }
            let resolution = ReadAloudAnchor.locate(offset: readingAnchor.expectedOffset - start,
                                                    anchor: readingAnchor.line, prefix: readingAnchor.prefix, in: line)
            let offset = start + resolution.offset
            let confident = readingAnchor.prefix != nil && (resolution.confidence == .exact || resolution.confidence == .relocated)
            if let bestAnchor, bestAnchor.confident == confident {
                let expected = readingAnchor.expectedOffset
                guard abs(offset - expected) < abs(bestAnchor.offset - expected) else { return }
            } else if bestAnchor?.confident == true, !confident {
                return
            }
            bestAnchor = (offset, confident)
        }

        private func headingTitle(for line: String) throws -> String? {
            if isDefaultPattern {
                let trimmed = line.drop(while: { $0 == "\t" || $0 == " " || $0 == "　" })
                guard let first = trimmed.first, first == "第" || first == "c" || first == "C" else { return nil }
            }
            let deadline = Date().addingTimeInterval(0.1)
            var found: NSTextCheckingResult?
            var timedOut = false
            heading.enumerateMatches(in: line, options: [.reportProgress], range: NSRange(line.startIndex..., in: line)) { match, _, stop in
                if Task.isCancelled || Date() >= deadline {
                    timedOut = true
                    stop.pointee = true
                } else if let match, match.range.length > 0 {
                    found = match
                    stop.pointee = true
                }
            }
            try Task.checkCancellation()
            guard !timedOut else { throw LocalBookImportError.invalid("章节规则匹配超时，请简化正则表达式。") }
            guard let found else { return nil }
            let originalTitle = line.trimmingCharacters(in: .whitespaces)
            guard !replacement.isEmpty else { return originalTitle }
            let value = heading.replacementString(for: found, in: line, offset: 0, template: replacement)
            let replaced = (line as NSString).replacingCharacters(in: found.range, with: value)
                .trimmingCharacters(in: .whitespacesAndNewlines).nonEmptySingleLine
            return replaced ?? originalTitle
        }

        private mutating func startContinuation(at offset: Int) throws {
            try flush()
            chapterStart = offset
            title = "正文 · \(chapters.count + 1)"
        }

        private mutating func flush() throws {
            guard !paragraphs.isEmpty else { return }
            try Task.checkCancellation()
            guard chapters.count < LocalTXTChapterCatalog.maximumChapters else {
                throw LocalBookImportError.invalid("TXT 目录超过 10 万章，请调整章节规则或拆分文件。")
            }
            let name = "chapter-\(chapters.count).html"
            var chapter = LocalBook.Chapter(path: subdirectory.isEmpty ? name : "\(subdirectory)/\(name)",
                                            title: title, sourceUTF16Offset: chapterStart)
            if output != nil {
                let text = title + "\n" + paragraphs.joined(separator: "\n") + "\n"
                let bytes = text.utf8
                guard bytes.count <= LocalTXTChapterCatalog.maximumChapterBytes else {
                    throw LocalBookImportError.invalid("TXT 单章生成数据过大，请缩短章节标题替换规则。")
                }
                chapter.txtByteRange = .init(offset: packedOffset, length: bytes.count)
                packedOffset += UInt64(bytes.count)
                packedBuffer.append(contentsOf: bytes)
                if packedBuffer.count >= 512 * 1_024 { try flushPackedBuffer() }
            }
            chapters.append(chapter)
            paragraphs.removeAll(keepingCapacity: true)
            bodyUnits = 0
        }

        private mutating func flushPackedBuffer() throws {
            guard let output, !packedBuffer.isEmpty else { return }
            try output.write(contentsOf: packedBuffer)
            packedBuffer.removeAll(keepingCapacity: true)
        }
    }
}
