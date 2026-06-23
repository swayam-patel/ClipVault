// MARK: - ClipboardMonitor.swift
//
// Fix 1 — Empty copies: changeCount fires twice on most ⌘C operations —
//   once when the app clears the pasteboard, once when it writes content.
//   We debounce by waiting one extra poll cycle before reading, so we always
//   see the final written state, not the momentary empty state.
//   Additionally we explicitly reject empty/whitespace-only content at every branch.
//
// Fix 2 — Files: detect public.file-url items and copy the file into the vault.

import Foundation
import AppKit
import Combine

final class ClipboardMonitor: ObservableObject {

    let newItemPublisher = PassthroughSubject<HistoryItem, Never>()

    private let store: ClipboardStore
    private let settings: SettingsManager

    private var timer: Timer?
    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    private var isRunning = false
    private let pollInterval: TimeInterval = 0.75

    // Debounce: when changeCount changes, wait one more cycle before reading
    private var pendingRead = false

    init(store: ClipboardStore, settings: SettingsManager) {
        self.store    = store
        self.settings = settings
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.checkForChanges()
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
        pendingRead = false
    }

    // MARK: - Detection

    private func checkForChanges() {
        let pb = NSPasteboard.general
        let current = pb.changeCount

        if current != lastChangeCount {
            lastChangeCount = current
            // Mark that we want to read, but wait one cycle.
            // This skips the "clear" event and picks up the "write" event.
            pendingRead = true
            return
        }

        // One cycle has passed since the count changed — now read.
        if pendingRead {
            pendingRead = false
            guard settings.isVaultingEnabled else { return }
            processCurrentPasteboardContents(pb)
        }
    }

    // MARK: - Content Processing

    private func processCurrentPasteboardContents(_ pb: NSPasteboard) {

        // 1. File URLs — must be checked before text because Finder also sets a string type
        if settings.storeFiles {
            let fileURLType = NSPasteboard.PasteboardType("public.file-url")
            // Some apps write multiple files; we take the first one
            if let items = pb.pasteboardItems,
               let fileItem = items.first(where: { $0.types.contains(fileURLType) }),
               let urlString = fileItem.string(forType: fileURLType),
               let fileURL = URL(string: urlString),
               fileURL.isFileURL {
                processFileURL(fileURL)
                return
            }
        }

        // 2. Explicit URL pasteboard type (browsers, Safari)
        if let urlStr = pb.string(forType: .URL)
                     ?? pb.string(forType: NSPasteboard.PasteboardType("public.url")),
           !urlStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           urlStr.isLikelyURL {
            emit(HistoryItem.link(urlString: urlStr.trimmingCharacters(in: .whitespacesAndNewlines)))
            return
        }

        // 3. Rich text — skip if plain content is empty or a bare URL
        if let rtfData = pb.data(forType: .rtf),
           let plain = pb.string(forType: .string) {
            let trimmed = plain.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }   // ← reject empty RTF copies
            if trimmed.isLikelyURL {
                emit(HistoryItem.link(urlString: trimmed))
            } else {
                emit(HistoryItem.richText(plain: plain, rtf: rtfData))
            }
            return
        }

        // 4. Plain text
        if let string = pb.string(forType: .string) {
            let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }   // ← reject empty/whitespace copies
            emit(trimmed.isLikelyURL ? HistoryItem.link(urlString: trimmed)
                                     : HistoryItem.plainText(trimmed))
            return
        }

        // 5. Image
        if settings.storeImages,
           let image = NSImage(pasteboard: pb),
           image.isValid,
           image.size.width > 0, image.size.height > 0 {     // ← reject zero-size images
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let self else { return }
                if let name = self.store.saveImage(image) {
                    DispatchQueue.main.async { self.emit(HistoryItem.image(fileName: name)) }
                }
            }
        }

        // If we reach here without returning, the pasteboard had content we
        // don't recognise (e.g. proprietary app data) — silently ignore it.
    }

    // MARK: - File Handling

    private func processFileURL(_ fileURL: URL) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }

            let path = fileURL.path
            // Reject directories
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir),
                  !isDir.boolValue else {
                print("[ClipboardMonitor] Skipping directory: \(path)")
                return
            }

            // Enforce size limit
            let attrs = try? FileManager.default.attributesOfItem(atPath: path)
            let size  = (attrs?[.size] as? Int) ?? 0
            guard size <= self.settings.maxFileSizeBytes else {
                let mb = size / (1024 * 1024)
                print("[ClipboardMonitor] File too large (\(mb) MB), skipping: \(path)")
                return
            }

            // Copy file into vault
            guard let storedName = self.store.saveFile(from: fileURL) else { return }
            let item = HistoryItem.file(originalPath: path, storedName: storedName)
            DispatchQueue.main.async { self.emit(item) }
        }
    }

    private func emit(_ item: HistoryItem) {
        store.insert(item)
        newItemPublisher.send(item)
    }
}
