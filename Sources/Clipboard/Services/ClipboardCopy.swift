import AppKit

/// Stage and validate all representations before touching the destination.
enum ClipboardCopy: Sendable {
    case text(String)
    case files([URL])
    case image(Data)

    @concurrent
    static func prepareForPaste(_ item: ClipItem, images: URL) async throws -> ClipboardCopy {
        try Task.checkCancellation()
        return try prepare(item, images: images)
    }

    static func prepare(_ item: ClipItem, images: URL) throws -> ClipboardCopy {
        switch item.kind {
        case .text:
            guard let text = item.text, !text.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            return .text(text)
        case .files:
            guard let paths = item.files, !paths.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
            let urls = try paths.map { path in
                guard path.hasPrefix("/"), FileManager.default.isReadableFile(atPath: path) else {
                    throw CocoaError(.fileReadNoSuchFile)
                }
                return URL(fileURLWithPath: path)
            }
            return .files(urls)
        case .image:
            guard let name = item.imageFileName, name == "\(item.id.uuidString).png" else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return .image(try ClipboardImages.readPNG(at: images.appendingPathComponent(name)))
        }
    }

    @MainActor
    func write(to pasteboard: NSPasteboard) -> Bool {
        let objects: [NSPasteboardWriting]
        switch self {
        case .text(let text):
            let value = NSPasteboardItem()
            guard value.setString(text, forType: .string) else { return false }
            objects = [value]
        case .image(let data):
            let value = NSPasteboardItem()
            guard value.setData(data, forType: .png) else { return false }
            objects = [value]
        case .files(let urls):
            objects = urls.map { $0 as NSURL }
        }
        pasteboard.clearContents()
        return pasteboard.writeObjects(objects)
    }
}
