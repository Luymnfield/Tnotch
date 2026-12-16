import AVFoundation
import AppKit
import Foundation
import PDFKit
import UniformTypeIdentifiers

public enum FileConversionTarget: String, CaseIterable, Identifiable, Sendable {
    case png = "PNG"
    case jpeg = "JPEG"
    case heic = "HEIC"
    case tiff = "TIFF"
    case pdf = "PDF"
    case m4a = "M4A Audio"
    case mp4 = "MP4 Video"
    case txt = "Plain Text"
    case rtf = "Rich Text (RTF)"
    case html = "HTML"

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .png: return "png"
        case .jpeg: return "jpg"
        case .heic: return "heic"
        case .tiff: return "tiff"
        case .pdf: return "pdf"
        case .m4a: return "m4a"
        case .mp4: return "mp4"
        case .txt: return "txt"
        case .rtf: return "rtf"
        case .html: return "html"
        }
    }
}

/// Non-destructive format converter for staged Shelf items (images, media, and rich/plain text).
public enum FileConverterService {
    public static func availableTargets(for url: URL) -> [FileConversionTarget] {
        let ext = url.pathExtension.lowercased()
        let type = UTType(filenameExtension: ext)

        if type?.conforms(to: .image) == true || ["png", "jpg", "jpeg", "heic", "tiff", "bmp", "gif", "webp"].contains(ext) {
            return [.png, .jpeg, .heic, .tiff, .pdf].filter { $0.fileExtension != ext }
        }
        if type?.conforms(to: .audiovisualContent) == true || ["mp4", "mov", "m4v", "m4a", "mp3", "wav", "aiff"].contains(ext) {
            return [.m4a, .mp4].filter { $0.fileExtension != ext }
        }
        if type?.conforms(to: .text) == true || ["txt", "md", "rtf", "html", "htm", "json", "swift"].contains(ext) {
            return [.txt, .rtf, .html, .pdf].filter { $0.fileExtension != ext }
        }
        return []
    }

    public static func convert(sourceURL: URL, to target: FileConversionTarget) async throws -> URL {
        let outputURL = uniqueOutputURL(near: sourceURL, targetExtension: target.fileExtension)

        switch target {
        case .png, .jpeg, .heic, .tiff:
            try convertImage(sourceURL: sourceURL, to: target, destinationURL: outputURL)
            return outputURL
        case .pdf:
            if availableTargets(for: sourceURL).contains(.png) || ["png", "jpg", "jpeg", "heic", "tiff"].contains(sourceURL.pathExtension.lowercased()) {
                try convertImageToPDF(sourceURL: sourceURL, destinationURL: outputURL)
            } else {
                try convertTextToPDF(sourceURL: sourceURL, destinationURL: outputURL)
            }
            return outputURL
        case .m4a, .mp4:
            try await convertMedia(sourceURL: sourceURL, to: target, destinationURL: outputURL)
            return outputURL
        case .txt, .rtf, .html:
            try convertRichText(sourceURL: sourceURL, to: target, destinationURL: outputURL)
            return outputURL
        }
    }

    private static func uniqueOutputURL(near sourceURL: URL, targetExtension: String) -> URL {
        let dir = sourceURL.deletingLastPathComponent()
        let base = sourceURL.deletingPathExtension().lastPathComponent
        var candidate = dir.appendingPathComponent("\(base)-converted.\(targetExtension)")
        var idx = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base)-converted-\(idx).\(targetExtension)")
            idx += 1
        }
        return candidate
    }

    private static func convertImage(sourceURL: URL, to target: FileConversionTarget, destinationURL: URL) throws {
        guard let image = NSImage(contentsOf: sourceURL),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else {
            throw NSError(domain: "FileConverter", code: -1, userInfo: [NSLocalizedDescriptionKey: "Unable to read image"])
        }

        let encoded: Data?
        switch target {
        case .png:
            encoded = rep.representation(using: .png, properties: [:])
        case .jpeg:
            encoded = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.90])
        case .tiff:
            encoded = rep.representation(using: .tiff, properties: [:])
        case .heic:
            if let cgImg = rep.cgImage {
                let mutableData = NSMutableData()
                if let dest = CGImageDestinationCreateWithData(mutableData, UTType.heic.identifier as CFString, 1, nil) {
                    CGImageDestinationAddImage(dest, cgImg, nil)
                    if CGImageDestinationFinalize(dest) {
                        encoded = mutableData as Data
                    } else {
                        encoded = nil
                    }
                } else {
                    encoded = nil
                }
            } else {
                encoded = nil
            }
        default:
            encoded = nil
        }

        guard let encoded else {
            throw NSError(domain: "FileConverter", code: -2, userInfo: [NSLocalizedDescriptionKey: "Image encoding failed"])
        }
        try encoded.write(to: destinationURL, options: .atomic)
    }

    private static func convertImageToPDF(sourceURL: URL, destinationURL: URL) throws {
        guard let image = NSImage(contentsOf: sourceURL),
              let page = PDFPage(image: image) else {
            throw NSError(domain: "FileConverter", code: -3, userInfo: [NSLocalizedDescriptionKey: "Failed to create PDF page"])
        }
        let doc = PDFDocument()
        doc.insert(page, at: 0)
        guard doc.write(to: destinationURL) else {
            throw NSError(domain: "FileConverter", code: -4, userInfo: [NSLocalizedDescriptionKey: "Failed to write PDF"])
        }
    }

    private static func convertRichText(sourceURL: URL, to target: FileConversionTarget, destinationURL: URL) throws {
        let attr = try NSAttributedString(url: sourceURL, options: [:], documentAttributes: nil)
        let range = NSRange(location: 0, length: attr.length)
        switch target {
        case .txt:
            try attr.string.write(to: destinationURL, atomically: true, encoding: .utf8)
        case .rtf:
            let data = try attr.data(from: range, documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
            try data.write(to: destinationURL, options: .atomic)
        case .html:
            let data = try attr.data(from: range, documentAttributes: [.documentType: NSAttributedString.DocumentType.html])
            try data.write(to: destinationURL, options: .atomic)
        default:
            break
        }
    }

    private static func convertTextToPDF(sourceURL: URL, destinationURL: URL) throws {
        let raw = (try? String(contentsOf: sourceURL, encoding: .utf8)) ?? ""
        let attr = NSAttributedString(
            string: raw,
            attributes: [.font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)]
        )
        let printInfo = NSPrintInfo()
        printInfo.paperSize = NSSize(width: 612, height: 792)
        printInfo.topMargin = 36
        printInfo.bottomMargin = 36
        printInfo.leftMargin = 36
        printInfo.rightMargin = 36

        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: 540, height: 720))
        textView.textStorage?.setAttributedString(attr)
        let pdfData = textView.dataWithPDF(inside: textView.bounds)
        try pdfData.write(to: destinationURL, options: .atomic)
    }

    private static func convertMedia(sourceURL: URL, to target: FileConversionTarget, destinationURL: URL) async throws {
        let asset = AVURLAsset(url: sourceURL)
        let preset = (target == .m4a) ? AVAssetExportPresetAppleM4A : AVAssetExportPresetHighestQuality
        guard let exporter = AVAssetExportSession(asset: asset, presetName: preset) else {
            throw NSError(domain: "FileConverter", code: -5, userInfo: [NSLocalizedDescriptionKey: "Unsupported media conversion"])
        }
        exporter.outputURL = destinationURL
        exporter.outputFileType = (target == .m4a) ? .m4a : .mp4
        await exporter.export()
        if let err = exporter.error {
            throw err
        }
    }
}
