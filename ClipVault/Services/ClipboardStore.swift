// MARK: - ClipboardStore.swift

import Foundation
import SQLite3
import AppKit

final class ClipboardStore {

    private let storeDirectory: URL
    private let imagesDirectory: URL
    private let filesDirectory: URL
    private var databaseURL: URL { storeDirectory.appendingPathComponent("history.sqlite") }

    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "com.clipvault.store", qos: .utility)

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        storeDirectory  = appSupport.appendingPathComponent("ClipVault", isDirectory: true)
        imagesDirectory = storeDirectory.appendingPathComponent("Images", isDirectory: true)
        filesDirectory  = storeDirectory.appendingPathComponent("Files", isDirectory: true)
        try? FileManager.default.createDirectory(at: storeDirectory,  withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: filesDirectory,  withIntermediateDirectories: true)
        openDatabase()
        createTableIfNeeded()
    }

    deinit { sqlite3_close(db) }

    // MARK: - Setup

    private func openDatabase() {
        guard sqlite3_open(databaseURL.path, &db) == SQLITE_OK else {
            print("[ClipboardStore] Failed to open database"); return
        }
        sqlite3_exec(db, "PRAGMA journal_mode=WAL;", nil, nil, nil)
    }

    private func createTableIfNeeded() {
        let sql = """
        CREATE TABLE IF NOT EXISTS history (
            id                TEXT PRIMARY KEY,
            content_type      TEXT NOT NULL,
            timestamp         REAL NOT NULL,
            text_content      TEXT,
            rtf_data          BLOB,
            image_file_name   TEXT,
            link_title        TEXT,
            file_stored_name  TEXT
        );
        CREATE INDEX IF NOT EXISTS idx_timestamp ON history(timestamp DESC);
        """
        sqlite3_exec(db, sql, nil, nil, nil)
        // Migrations for older databases
        sqlite3_exec(db, "ALTER TABLE history ADD COLUMN link_title TEXT;",       nil, nil, nil)
        sqlite3_exec(db, "ALTER TABLE history ADD COLUMN file_stored_name TEXT;", nil, nil, nil)
    }

    // MARK: - Public API

    func loadAll() -> [HistoryItem] {
        var items: [HistoryItem] = []
        queue.sync { items = _fetchAll() }
        return items
    }

    func insert(_ item: HistoryItem) {
        queue.async { self._insert(item) }
    }

    func updateLinkTitle(_ title: String, for id: UUID) {
        queue.async {
            let sql = "UPDATE history SET link_title = ? WHERE id = ?;"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(self.db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_text(stmt, 1, title,           -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, id.uuidString,   -1, SQLITE_TRANSIENT)
            sqlite3_step(stmt)
        }
    }

    func delete(_ item: HistoryItem) {
        queue.async {
            self._delete(id: item.id.uuidString)
            if let fn = item.imageFileName {
                try? FileManager.default.removeItem(at: self.imagesDirectory.appendingPathComponent(fn))
            }
            if let fn = item.fileStoredName {
                try? FileManager.default.removeItem(at: self.filesDirectory.appendingPathComponent(fn))
            }
        }
    }

    func deleteAll() {
        queue.async {
            sqlite3_exec(self.db, "DELETE FROM history;", nil, nil, nil)
            for dir in [self.imagesDirectory, self.filesDirectory] {
                let files = (try? FileManager.default.contentsOfDirectory(
                    at: dir, includingPropertiesForKeys: nil)) ?? []
                files.forEach { try? FileManager.default.removeItem(at: $0) }
            }
        }
    }

    func trim(to maxCount: Int) {
        queue.async {
            let sql = """
            SELECT id, image_file_name, file_stored_name FROM history
            ORDER BY timestamp DESC LIMIT -1 OFFSET ?;
            """
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(self.db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
            sqlite3_bind_int(stmt, 1, Int32(maxCount))
            var rows: [(id: String, imgName: String?, fileName: String?)] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                let id  = sqlite3_column_text(stmt, 0).map { String(cString: $0) } ?? ""
                let img = sqlite3_column_text(stmt, 1).map { String(cString: $0) }
                let fil = sqlite3_column_text(stmt, 2).map { String(cString: $0) }
                rows.append((id, img, fil))
            }
            sqlite3_finalize(stmt)
            for row in rows {
                self._delete(id: row.id)
                if let fn = row.imgName {
                    try? FileManager.default.removeItem(at: self.imagesDirectory.appendingPathComponent(fn))
                }
                if let fn = row.fileName {
                    try? FileManager.default.removeItem(at: self.filesDirectory.appendingPathComponent(fn))
                }
            }
        }
    }

    // MARK: - Image Storage

    func saveImage(_ image: NSImage) -> String? {
        guard let tiff = image.tiffRepresentation,
              let rep  = NSBitmapImageRep(data: tiff),
              let png  = rep.representation(using: .png, properties: [:]) else { return nil }
        guard png.count < 10 * 1024 * 1024 else {
            print("[ClipboardStore] Image >10 MB, skipping."); return nil
        }
        let name = "\(UUID().uuidString).png"
        let url  = imagesDirectory.appendingPathComponent(name)
        do { try png.write(to: url, options: .atomic); return name }
        catch { print("[ClipboardStore] Image save failed: \(error)"); return nil }
    }

    // MARK: - File Storage

    /// Copies the source file into the Files/ vault directory.
    /// Returns the stored filename, or nil if copying failed.
    func saveFile(from sourceURL: URL) -> String? {
        let ext  = sourceURL.pathExtension
        let name = ext.isEmpty ? UUID().uuidString : "\(UUID().uuidString).\(ext)"
        let dest = filesDirectory.appendingPathComponent(name)
        do {
            try FileManager.default.copyItem(at: sourceURL, to: dest)
            return name
        } catch {
            print("[ClipboardStore] File copy failed: \(error)")
            return nil
        }
    }

    /// Returns the full URL of a stored file inside the vault.
    func fileURL(forStoredName name: String) -> URL {
        filesDirectory.appendingPathComponent(name)
    }

    var imageStorageDirectory: URL { imagesDirectory }
    var fileStorageDirectory: URL  { filesDirectory  }

    // MARK: - SQLite Internals

    private func _fetchAll() -> [HistoryItem] {
        let sql = """
        SELECT id, content_type, timestamp, text_content,
               rtf_data, image_file_name, link_title, file_stored_name
        FROM history ORDER BY timestamp DESC;
        """
        var stmt: OpaquePointer?
        var items: [HistoryItem] = []
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }

        while sqlite3_step(stmt) == SQLITE_ROW {
            guard
                let idStr   = sqlite3_column_text(stmt, 0).map({ String(cString: $0) }),
                let typeStr = sqlite3_column_text(stmt, 1).map({ String(cString: $0) }),
                let id      = UUID(uuidString: idStr),
                let type    = ClipboardContentType(rawValue: typeStr)
            else { continue }

            let ts              = Date(timeIntervalSince1970: sqlite3_column_double(stmt, 2))
            let textContent     = sqlite3_column_text(stmt, 3).map { String(cString: $0) }
            var rtfData: Data?  = nil
            if sqlite3_column_type(stmt, 4) != SQLITE_NULL,
               let bytes = sqlite3_column_blob(stmt, 4) {
                rtfData = Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, 4)))
            }
            let imageFileName   = sqlite3_column_text(stmt, 5).map { String(cString: $0) }
            let linkTitle       = sqlite3_column_text(stmt, 6).map { String(cString: $0) }
            let fileStoredName  = sqlite3_column_text(stmt, 7).map { String(cString: $0) }

            items.append(HistoryItem(
                id: id, contentType: type, timestamp: ts,
                textContent: textContent, rtfData: rtfData,
                imageFileName: imageFileName, linkTitle: linkTitle,
                fileStoredName: fileStoredName
            ))
        }
        return items
    }

    private func _insert(_ item: HistoryItem) {
        let sql = """
        INSERT OR IGNORE INTO history
            (id, content_type, timestamp, text_content,
             rtf_data, image_file_name, link_title, file_stored_name)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?);
        """
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt,   1, item.id.uuidString,         -1, SQLITE_TRANSIENT)
        sqlite3_bind_text(stmt,   2, item.contentType.rawValue,  -1, SQLITE_TRANSIENT)
        sqlite3_bind_double(stmt, 3, item.timestamp.timeIntervalSince1970)

        if let t = item.textContent    { sqlite3_bind_text(stmt, 4, t, -1, SQLITE_TRANSIENT) }
        else { sqlite3_bind_null(stmt, 4) }

        if let r = item.rtfData {
            r.withUnsafeBytes { sqlite3_bind_blob(stmt, 5, $0.baseAddress, Int32(r.count), SQLITE_TRANSIENT) }
        } else { sqlite3_bind_null(stmt, 5) }

        if let f = item.imageFileName  { sqlite3_bind_text(stmt, 6, f, -1, SQLITE_TRANSIENT) }
        else { sqlite3_bind_null(stmt, 6) }

        if let l = item.linkTitle      { sqlite3_bind_text(stmt, 7, l, -1, SQLITE_TRANSIENT) }
        else { sqlite3_bind_null(stmt, 7) }

        if let s = item.fileStoredName { sqlite3_bind_text(stmt, 8, s, -1, SQLITE_TRANSIENT) }
        else { sqlite3_bind_null(stmt, 8) }

        sqlite3_step(stmt)
    }

    private func _delete(id: String) {
        let sql = "DELETE FROM history WHERE id = ?;"
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, id, -1, SQLITE_TRANSIENT)
        sqlite3_step(stmt)
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
