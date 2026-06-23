// MARK: - HistoryItem.swift

import Foundation
import AppKit

enum ClipboardContentType: String, Codable {
    case plainText = "plainText"
    case richText  = "richText"
    case image     = "image"
    case link      = "link"
    case file      = "file"

    var icon: String {
        switch self {
        case .plainText: return "doc.text"
        case .richText:  return "doc.richtext"
        case .image:     return "photo"
        case .link:      return "link"
        case .file:      return "doc"
        }
    }

    var label: String {
        switch self {
        case .plainText: return "Text"
        case .richText:  return "Rich Text"
        case .image:     return "Image"
        case .link:      return "Link"
        case .file:      return "File"
        }
    }
}

struct HistoryItem: Identifiable, Codable, Equatable {
    let id: UUID
    let contentType: ClipboardContentType
    let timestamp: Date

    let textContent: String?      // plain/rich text body; also raw URL string for links
    let rtfData: Data?
    let imageFileName: String?    // PNG filename inside Images/
    var linkTitle: String?        // fetched async; nil until resolved

    // File support
    // fileStoredName: filename inside Files/ directory (copy of the original)
    // textContent holds the original path for display
    let fileStoredName: String?

    // MARK: - Computed

    var previewText: String {
        switch contentType {
        case .plainText, .richText:
            let normalized = (textContent ?? "")
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            return normalized.isEmpty ? "(empty)" : normalized
        case .link:
            return linkTitle ?? textContent ?? ""
        case .image:
            return "Image"
        case .file:
            return (textContent as NSString?)?.lastPathComponent ?? "File"
        }
    }

    /// Original filename (last path component of textContent).
    var fileName: String? {
        (textContent as NSString?)?.lastPathComponent
    }

    /// File extension, lowercased.
    var fileExtension: String? {
        (textContent as NSString?)?.pathExtension.lowercased()
    }

    var linkURLString: String? { contentType == .link ? textContent : nil }
    var linkURL: URL?          { linkURLString.flatMap { URL(string: $0) } }
    var linkHost: String?      { linkURL?.host }

    func imageFilePath(in directory: URL) -> URL? {
        imageFileName.map { directory.appendingPathComponent($0) }
    }
    func loadImage(from directory: URL) -> NSImage? {
        imageFilePath(in: directory).flatMap { NSImage(contentsOf: $0) }
    }

    static func == (lhs: HistoryItem, rhs: HistoryItem) -> Bool { lhs.id == rhs.id }
}

// MARK: - Factory

extension HistoryItem {
    static func plainText(_ text: String) -> HistoryItem {
        HistoryItem(id: UUID(), contentType: .plainText, timestamp: Date(),
                    textContent: text, rtfData: nil, imageFileName: nil,
                    linkTitle: nil, fileStoredName: nil)
    }
    static func richText(plain: String, rtf: Data) -> HistoryItem {
        HistoryItem(id: UUID(), contentType: .richText, timestamp: Date(),
                    textContent: plain, rtfData: rtf, imageFileName: nil,
                    linkTitle: nil, fileStoredName: nil)
    }
    static func image(fileName: String) -> HistoryItem {
        HistoryItem(id: UUID(), contentType: .image, timestamp: Date(),
                    textContent: nil, rtfData: nil, imageFileName: fileName,
                    linkTitle: nil, fileStoredName: nil)
    }
    static func link(urlString: String) -> HistoryItem {
        HistoryItem(id: UUID(), contentType: .link, timestamp: Date(),
                    textContent: urlString, rtfData: nil, imageFileName: nil,
                    linkTitle: nil, fileStoredName: nil)
    }
    /// originalPath: the source path shown in the UI.
    /// storedName: filename of the copy inside the Files/ vault directory.
    static func file(originalPath: String, storedName: String) -> HistoryItem {
        HistoryItem(id: UUID(), contentType: .file, timestamp: Date(),
                    textContent: originalPath, rtfData: nil, imageFileName: nil,
                    linkTitle: nil, fileStoredName: storedName)
    }
}

// MARK: - URL Detection

extension String {
    var isLikelyURL: Bool {
        let t = trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.contains(" "), !t.contains("\n") else { return false }
        guard let url = URL(string: t),
              let scheme = url.scheme?.lowercased(),
              ["http", "https", "ftp"].contains(scheme),
              url.host != nil else { return false }
        return true
    }
}
