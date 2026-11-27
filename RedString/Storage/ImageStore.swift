import AppKit
import ImageIO
import UniformTypeIdentifiers

/// An image ready to be embedded in a case file.
struct ImportedImage: Sendable {
    let id: String
    let data: Data
    let pixelSize: CGSize

    var aspect: Double {
        pixelSize.height > 0 ? Double(pixelSize.width / pixelSize.height) : 1
    }
}

enum ImageImporter {
    static let openPanelTypes: [UTType] = [.png, .jpeg, .heic, .webP, .tiff, .gif, .bmp, .image]

    /// Passthrough formats that are stored as-is. Everything else is re-encoded as PNG.
    private static let keptTypes: Set<String> = [
        UTType.png.identifier, UTType.jpeg.identifier, UTType.heic.identifier,
        UTType.webP.identifier, UTType.gif.identifier,
    ]

    static func prepare(_ data: Data) -> ImportedImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let typeID = CGImageSourceGetType(source) as String?
        else { return nil }

        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
        var width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
        var height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
        let orientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        if (5...8).contains(orientation) { swap(&width, &height) }
        guard width > 0, height > 0 else { return nil }

        var storedData = data
        var ext = UTType(typeID)?.preferredFilenameExtension ?? "img"
        if !keptTypes.contains(typeID) {
            guard let png = reencodeAsPNG(source) else { return nil }
            storedData = png
            ext = "png"
        }
        return ImportedImage(id: "\(UUID().uuidString).\(ext)", data: storedData, pixelSize: CGSize(width: width, height: height))
    }

    static func load(url: URL) -> ImportedImage? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return prepare(data)
    }

    private static func reencodeAsPNG(_ source: CGImageSource) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 8192,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    // MARK: Pasteboard

    @MainActor
    static func images(from pasteboard: NSPasteboard) -> [ImportedImage] {
        let urlOptions: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: urlOptions) as? [URL], !urls.isEmpty {
            let loaded = urls.compactMap(load(url:))
            if !loaded.isEmpty { return loaded }
        }
        let preferred: [NSPasteboard.PasteboardType] = [
            .png,
            NSPasteboard.PasteboardType(UTType.jpeg.identifier),
            NSPasteboard.PasteboardType(UTType.heic.identifier),
            NSPasteboard.PasteboardType(UTType.webP.identifier),
            .tiff,
        ]
        for type in preferred {
            if let data = pasteboard.data(forType: type), let image = prepare(data) {
                return [image]
            }
        }
        return []
    }

    @MainActor
    static func openPanel(attachedTo window: NSWindow?) async -> [ImportedImage] {
        let panel = NSOpenPanel()
        panel.title = "Import Evidence Photos"
        panel.prompt = "Pin to Board"
        panel.allowedContentTypes = openPanelTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false

        let response: NSApplication.ModalResponse
        if let window {
            response = await panel.beginSheetModal(for: window)
        } else {
            response = panel.runModal()
        }
        guard response == .OK else { return [] }
        return panel.urls.compactMap(load(url:))
    }
}

/// Downsampled, display-sized images keyed by image ID. Full-resolution decoding is reserved for the lightbox.
@MainActor
final class ThumbnailCache {
    static let shared = ThumbnailCache()

    private var cache: [String: NSImage] = [:]

    func image(id: String, data: Data?) -> NSImage? {
        if let hit = cache[id] { return hit }
        guard let data,
              let source = CGImageSourceCreateWithData(data as CFData, nil)
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: 1400,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width / 2, height: cg.height / 2))
        cache[id] = image
        return image
    }
}
