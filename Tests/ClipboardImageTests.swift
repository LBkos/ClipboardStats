import AppKit
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import ClipboardStats

struct ClipboardImageTests {
    private func sample(_ type: UTType) throws -> Data {
        let context = try #require(CGContext(data: nil, width: 960, height: 640, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 0.2, green: 0.6, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 960, height: 640))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        try #require(CGImageDestinationFinalize(destination))
        return output as Data
    }

    @Test(arguments: [UTType.png, UTType.tiff])
    func backgroundConversionAndPreview(type: UTType) async throws {
        let directory = try TestDirectory()
        let id = UUID()
        let input = try sample(type)
        let root = directory.root
        let files = try await Task.detached {
            #expect(pthread_main_np() == 0)
            return try ClipboardImages.save(input, id: id, in: root)
        }.value
        #expect(files.imageFileName == "\(id.uuidString).png")
        #expect(files.thumbnailFileName == "\(id.uuidString)-thumb.png")
        let data = try ClipboardImages.readPNG(at: directory.url(files.imageFileName))
        if type == .png { #expect(data == input) }
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        #expect(CGImageSourceGetType(source) as String? == UTType.png.identifier)
        let original = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(original.width == 960 && original.height == 640)
        let smallData = try ClipboardImages.readPNG(at: directory.url(files.thumbnailFileName))
        let smallSource = try #require(CGImageSourceCreateWithData(smallData as CFData, nil))
        let thumbnail = try #require(CGImageSourceCreateImageAtIndex(smallSource, 0, nil))
        #expect(thumbnail.width == 480 && thumbnail.height == 320)
    }

    @Test func invalidInputAndFailedThumbnailWriteDoNotLeaveImageFiles() throws {
        let directory = try TestDirectory()
        let id = UUID()
        #expect(throws: ClipboardImages.ImageError.self) {
            try ClipboardImages.save(Data("invalid".utf8), id: id, in: directory.root)
        }
        let input = try sample(.png)
        try directory.file("\(id.uuidString)-thumb.png/blocked")
        #expect(throws: (any Error).self) {
            try ClipboardImages.save(input, id: id, in: directory.root)
        }
        #expect(!directory.exists("\(id.uuidString).png"))
    }

    @Test func copyingRejectsMissingWrongFormatTruncatedAndDamagedFiles() throws {
        let directory = try TestDirectory()
        let url = directory.url("copy.png")
        #expect(throws: (any Error).self) { try ClipboardImages.readPNG(at: url) }
        let valid = try sample(.png)
        var damaged = valid
        damaged[damaged.count / 2] ^= 0x80
        for input in [Data(), try sample(.tiff), valid.dropLast(), damaged] {
            try input.write(to: url)
            #expect(throws: ClipboardImages.ImageError.self) { try ClipboardImages.readPNG(at: url) }
        }
        try valid.write(to: url)
        #expect(try ClipboardImages.readPNG(at: url) == valid)
    }

    @Test @MainActor func cacheReusesAndReleasesPreviews() async throws {
        let directory = try TestDirectory()
        let cache = ThumbnailCache()
        let id = UUID()
        let name = "\(id.uuidString)-thumb.png"
        let item = ClipItem(id: id, kind: .image, thumbnailFileName: name)
        try sample(.png).write(to: directory.url(name))
        let first = try #require(await cache.image(for: item, directory: directory.root))
        #expect(first.size.width == 480)
        try directory.manager.removeItem(at: directory.url(name))
        let cached = await cache.image(for: item, directory: directory.root)
        #expect(cached === first)
        cache.remove(id)
        #expect(await cache.image(for: item, directory: directory.root) == nil)
        cache.insertDemo(first, for: id)
        #expect(await cache.image(for: item, directory: nil) === first)
        cache.removeAll()
        #expect(await cache.image(for: item, directory: nil) == nil)
    }

    @Test @MainActor func captureCopyAndDeleteClearFilesAndPreview() async throws {
        let directory = try TestDirectory()
        let store = ClipboardViewModel(directory: directory.root, watch: false)
        let png = try sample(.png)
        store.addImage(png, source: nil)
        await store.waitForPendingChanges()
        let item = try #require(store.items.first)
        #expect(item.kind == .image)
        let full = try #require(await store.fullImage(for: item))
        #expect(full.size.width == 960 && full.size.height == 640)
        #expect(await store.thumbnailImage(for: item) != nil)
        let copy = try ClipboardCopy.prepare(item, images: directory.url("images"))
        guard case .image(let bytes) = copy else {
            Issue.record("Expected an image payload")
            return
        }
        #expect(bytes == png)

        store.delete(item)
        await store.waitForPendingChanges()
        #expect(store.items.isEmpty)
        #expect(await store.thumbnailImage(for: item) == nil)
        #expect(try directory.manager.contentsOfDirectory(atPath: directory.url("images").path).isEmpty)
    }
}
