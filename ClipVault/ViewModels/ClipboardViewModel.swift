// MARK: - ClipboardViewModel.swift

import Foundation
import AppKit
import Combine

@MainActor
final class ClipboardViewModel: ObservableObject {

    @Published private(set) var history: [HistoryItem] = []
    @Published private(set) var filteredHistory: [HistoryItem] = []
    @Published var searchQuery: String = "" { didSet { applySearch() } }
    @Published var selectedItemID: UUID? = nil

    @Published private(set) var isSelectionMode: Bool = false
    @Published private(set) var selectedForDeletion: Set<UUID> = []

    let store: ClipboardStore
    let monitor: ClipboardMonitor
    let settings: SettingsManager

    private var cancellables = Set<AnyCancellable>()

    init(store: ClipboardStore, monitor: ClipboardMonitor, settings: SettingsManager) {
        self.store    = store
        self.monitor  = monitor
        self.settings = settings
        loadHistory()
        subscribeToMonitor()
    }

    // MARK: - Load

    private func loadHistory() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let items = self.store.loadAll()
            Task { @MainActor in
                self.history = items
                self.enforceLimitNow()
                self.applySearch()
            }
        }
    }

    private func subscribeToMonitor() {
        monitor.newItemPublisher
            .receive(on: DispatchQueue.main)
            .sink { [weak self] item in self?.handleNewItem(item) }
            .store(in: &cancellables)
    }

    // MARK: - New Item

    private func handleNewItem(_ item: HistoryItem) {
        let limit = settings.maxHistorySize

        // Dedup for text, rich text, links, and files (by original path)
        let dedupKey: String?
        switch item.contentType {
        case .plainText, .richText, .link:
            dedupKey = item.textContent
        case .file:
            dedupKey = item.textContent   // original file path
        case .image:
            dedupKey = nil               // images always added fresh
        }

        if let key = dedupKey,
           let idx = history.firstIndex(where: {
               $0.contentType == item.contentType && $0.textContent == key
           }) {
            let existing = history[idx]
            history.remove(at: idx)
            store.delete(existing)

            let refreshed = HistoryItem(
                id: UUID(), contentType: existing.contentType, timestamp: Date(),
                textContent: existing.textContent, rtfData: existing.rtfData,
                imageFileName: existing.imageFileName, linkTitle: existing.linkTitle,
                fileStoredName: existing.fileStoredName
            )
            history.insert(refreshed, at: 0)
            store.insert(refreshed)

            if refreshed.contentType == .link && refreshed.linkTitle == nil {
                fetchLinkTitle(for: refreshed)
            }
            applySearch()
            return
        }

        // Trim before inserting so limit is never exceeded
        if history.count >= limit {
            let overflow = history.suffix(from: limit - 1)
            overflow.forEach { store.delete($0) }
            history = Array(history.prefix(limit - 1))
        }

        history.insert(item, at: 0)
        applySearch()

        if item.contentType == .link { fetchLinkTitle(for: item) }
    }

    private func enforceLimitNow() {
        let limit = settings.maxHistorySize
        guard history.count > limit else { return }
        history.suffix(from: limit).forEach { store.delete($0) }
        history = Array(history.prefix(limit))
        store.trim(to: limit)
    }

    // MARK: - Link Title Fetch

    func fetchLinkTitle(for item: HistoryItem) {
        guard settings.fetchLinkTitles,
              item.contentType == .link,
              let url = item.linkURL else { return }

        Task.detached(priority: .utility) { [weak self] in
            guard let self else { return }
            guard let title = await Self.fetchPageTitle(from: url) else { return }
            await MainActor.run {
                if let idx = self.history.firstIndex(where: { $0.id == item.id }) {
                    let old = self.history[idx]
                    self.history[idx] = HistoryItem(
                        id: old.id, contentType: old.contentType, timestamp: old.timestamp,
                        textContent: old.textContent, rtfData: old.rtfData,
                        imageFileName: old.imageFileName, linkTitle: title,
                        fileStoredName: old.fileStoredName
                    )
                    self.applySearch()
                }
                self.store.updateLinkTitle(title, for: item.id)
            }
        }
    }

    private static func fetchPageTitle(from url: URL) async -> String? {
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("text/html", forHTTPHeaderField: "Accept")
        req.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode) else { return nil }
            let enc: String.Encoding = {
                if let name = http.textEncodingName {
                    let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
                    
                    if cf != kCFStringEncodingInvalidId {
                        let nsValue = CFStringConvertEncodingToNSStringEncoding(cf)
                        return String.Encoding(rawValue: UInt(nsValue))
                    }
                }
                return .utf8
            }()

            guard let html = String(data: data, encoding: enc) ?? String(data: data, encoding: .isoLatin1) else { return nil }
            guard let s1 = html.range(of: "<title",  options: .caseInsensitive),
                  let s2 = html.range(of: ">",        range: s1.upperBound..<html.endIndex),
                  let s3 = html.range(of: "</title>", options: .caseInsensitive, range: s2.upperBound..<html.endIndex)
            else { return nil }
            let raw = String(html[s2.upperBound..<s3.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "&amp;",  with: "&")
                .replacingOccurrences(of: "&lt;",   with: "<")
                .replacingOccurrences(of: "&gt;",   with: ">")
                .replacingOccurrences(of: "&quot;", with: "\"")
                .replacingOccurrences(of: "&#39;",  with: "'")
                .replacingOccurrences(of: "&nbsp;", with: " ")
            return raw.isEmpty ? nil : raw
        } catch { return nil }
    }

    // MARK: - Search

    func applySearch() {
        let q = searchQuery.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { filteredHistory = history; return }
        filteredHistory = history.filter { item in
            switch item.contentType {
            case .plainText, .richText:
                return item.textContent?.lowercased().contains(q) ?? false
            case .link:
                return (item.textContent?.lowercased().contains(q) ?? false)
                    || (item.linkTitle?.lowercased().contains(q) ?? false)
            case .file:
                // Search by filename
                return item.fileName?.lowercased().contains(q) ?? false
            case .image:
                return false
            }
        }
    }

    // MARK: - Restore

    func restore(_ item: HistoryItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        switch item.contentType {
        case .plainText:
            if let t = item.textContent { pb.setString(t, forType: .string) }
        case .richText:
            if let r = item.rtfData     { pb.setData(r, forType: .rtf) }
            if let t = item.textContent { pb.setString(t, forType: .string) }
        case .link:
            if let t = item.textContent {
                pb.setString(t, forType: .string)
                if let url = item.linkURL {
                    pb.setString(url.absoluteString, forType: NSPasteboard.PasteboardType("public.url"))
                }
            }
        case .image:
            if let img  = item.loadImage(from: store.imageStorageDirectory),
               let tiff = img.tiffRepresentation {
                pb.setData(tiff, forType: .tiff)
            }
        case .file:
            // Restore the vault copy back to the pasteboard as a file URL
            if let storedName = item.fileStoredName {
                let vaultURL = store.fileURL(forStoredName: storedName)
                pb.writeObjects([vaultURL as NSURL])
            }
        }
    }

    // MARK: - Delete

    func delete(_ item: HistoryItem) {
        store.delete(item)
        history.removeAll { $0.id == item.id }
        applySearch()
    }

    func clearAll() {
        store.deleteAll()
        history = []; filteredHistory = []; selectedItemID = nil
        exitSelectionMode()
    }

    // MARK: - Multi-select

    func enterSelectionMode(selecting id: UUID) { isSelectionMode = true; selectedForDeletion = [id] }
    func exitSelectionMode()                    { isSelectionMode = false; selectedForDeletion = [] }

    func toggleDeletionSelection(for id: UUID) {
        if selectedForDeletion.contains(id) {
            selectedForDeletion.remove(id)
            if selectedForDeletion.isEmpty { exitSelectionMode() }
        } else {
            selectedForDeletion.insert(id)
        }
    }

    func deleteSelected() {
        let ids = selectedForDeletion
        history.filter { ids.contains($0.id) }.forEach { store.delete($0) }
        history.removeAll { ids.contains($0.id) }
        applySearch(); exitSelectionMode()
    }

    // MARK: - Keyboard Navigation

    func selectNext() {
        let items = filteredHistory; guard !items.isEmpty else { return }
        if let cur = selectedItemID, let idx = items.firstIndex(where: { $0.id == cur }) {
            selectedItemID = items[min(idx + 1, items.count - 1)].id
        } else { selectedItemID = items.first?.id }
    }

    func selectPrevious() {
        let items = filteredHistory; guard !items.isEmpty else { return }
        if let cur = selectedItemID, let idx = items.firstIndex(where: { $0.id == cur }) {
            selectedItemID = items[max(idx - 1, 0)].id
        } else { selectedItemID = items.first?.id }
    }

    func restoreSelected() {
        guard let id   = selectedItemID,
              let item = filteredHistory.first(where: { $0.id == id }) else { return }
        restore(item)
    }

    var displayedItems: [HistoryItem] { filteredHistory }
    var isEmpty: Bool { filteredHistory.isEmpty }
    var isSearchActive: Bool { !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty }
}
