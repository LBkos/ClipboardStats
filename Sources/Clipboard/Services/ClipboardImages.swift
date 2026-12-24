import AppKit
import ImageIO
import OSLog
import UniformTypeIdentifiers
import zlib

/// CPU and file work runs on the serial history queue. Only the original
/// pasteboard data is needed here, never a live NSPasteboard or an AppKit view.
enum ClipboardImages {
    enum ImageError: Error {
        case invalidData
        case tooLarge
        case encodingFailed
    }

    private static let maximumBytes = 30_000_000
    private static let log = Logger(subsystem: "local.pasteboard.app", category: "images")
    static let thumbnailPixels = 480

    static func save(_ data: Data, id: UUID, in directory: URL) throws
        -> (imageFileName: String, thumbnailFileName: String) {
        try autoreleasepool {
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let type = CGImageSourceGetType(source) as String? else {
                throw ImageError.invalidData
            }

            let png: Data
            switch type {
            case UTType.png.identifier:
                try validatePNG(data, source: source)
                png = data
            case UTType.tiff.identifier:
                png = try encodePNG { CGImageDestinationAddImageFromSource($0, source, 0, nil) }
                guard png.count < maximumBytes else { throw ImageError.tooLarge }
            default:
                throw ImageError.invalidData
            }

            guard let preview = thumbnail(from: source) else { throw ImageError.invalidData }
            let thumbnailData = try encodePNG { CGImageDestinationAddImage($0, preview, nil) }
            let original = directory.appendingPathComponent("\(id.uuidString).png")
            let small = directory.appendingPathComponent("\(id.uuidString)-thumb.png")
            try png.write(to: original, options: .atomic)
            do {
                try thumbnailData.write(to: small, options: .atomic)
            } catch {
                // Both files belong to one new history entry. Avoid orphaning
                // the full-resolution image if the second write failed.
                _ = unlink(original.path)
                throw error
            }
            return (original.lastPathComponent, small.lastPathComponent)
        }
    }

    @concurrent
    static func fullImage(for item: ClipItem, in directory: URL) async throws -> CGImage {
        try Task.checkCancellation()
        guard case .image(let bytes) = try ClipboardCopy.prepare(item, images: directory),
              let source = CGImageSourceCreateWithData(bytes as CFData, nil) else { throw ImageError.invalidData }
        try Task.checkCancellation()
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, options) else { throw ImageError.invalidData }
        return image
    }

    static func readPNG(at url: URL) throws -> Data {
        let file = try FileHandle(forReadingFrom: url)
        defer {
            do { try file.close() }
            catch { log.error("Image close failed, code \((error as NSError).code)") }
        }
        guard let data = try file.read(upToCount: maximumBytes),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw ImageError.invalidData
        }
        try validatePNG(data, source: source)
        return data
    }

    // ImageIO permits partial decoding, including truncated PNGs. Verify the
    // stored chunks without expanding a full bitmap before replacing the clipboard.
    private static func validatePNG(_ data: Data, source: CGImageSource) throws {
        guard data.count < maximumBytes else { throw ImageError.tooLarge }
        guard data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else {
            throw ImageError.invalidData
        }
        try data.withUnsafeBytes { bytes in
            guard let start = bytes.bindMemory(to: Bytef.self).baseAddress else { throw ImageError.invalidData }
            var offset = 8
            var hasImageData = false
            while offset <= bytes.count - 12 {
                let length = Int(bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self).bigEndian)
                guard length <= bytes.count - offset - 12 else { throw ImageError.invalidData }
                let type = bytes.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self).bigEndian
                let payload = start.advanced(by: offset + 4)
                let expected = bytes.loadUnaligned(fromByteOffset: offset + 8 + length, as: UInt32.self).bigEndian
                guard crc32(0, payload, uInt(length + 4)) == expected else { throw ImageError.invalidData }
                offset += length + 12
                if type == 0x49444154 && length > 0 { hasImageData = true } // IDAT
                if type == 0x49454E44 && length == 0 && hasImageData && offset == bytes.count { return } // IEND
            }
            throw ImageError.invalidData
        }
    }

    private static func encodePNG(_ addImage: (CGImageDestination) -> Void) throws -> Data {
        let bytes = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
        else { throw ImageError.encodingFailed }
        addImage(destination)
        guard CGImageDestinationFinalize(destination) else { throw ImageError.encodingFailed }
        return bytes as Data
    }

    static func thumbnail(from source: CGImageSource) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailPixels,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
