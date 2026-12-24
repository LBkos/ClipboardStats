import Foundation

struct ClipItem: Identifiable, Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case text
        case image
        case files
    }

    let id: UUID
    var kind: Kind
    var text: String?
    var files: [String]?
    var imageFileName: String?
    var thumbnailFileName: String?
    var date: Date
    var pinned: Bool
    var appName: String?
    var appBundleID: String?

    init(id: UUID = UUID(),
         kind: Kind,
         text: String? = nil,
         files: [String]? = nil,
         imageFileName: String? = nil,
         thumbnailFileName: String? = nil,
         date: Date = Date(),
         pinned: Bool = false,
         appName: String? = nil,
         appBundleID: String? = nil) {
        self.id = id
        self.kind = kind
        self.text = text
        self.files = files
        self.imageFileName = imageFileName
        self.thumbnailFileName = thumbnailFileName
        self.date = date
        self.pinned = pinned
        self.appName = appName
        self.appBundleID = appBundleID
    }

    var previewText: String {
        switch kind {
        case .text:
            return text ?? ""
        case .files:
            return (files ?? []).joined(separator: "\n")
        case .image:
            return "Image"
        }
    }

    var primaryFileName: String? {
        files?.first.map { ($0 as NSString).lastPathComponent }
    }
}
