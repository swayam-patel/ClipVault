// MARK: - ClipboardItemRow.swift

import SwiftUI
import AppKit

struct ClipboardItemRow: View {

    let item: HistoryItem
    let isKeyboardSelected: Bool
    let isChecked: Bool
    let isSelectionMode: Bool
    let imageDirectory: URL
    let fileDirectory: URL
    let onCopy: () -> Void
    let onDelete: () -> Void
    let onLongPress: () -> Void
    let onToggleCheck: () -> Void

    @State private var thumbnailImage: NSImage? = nil
    @State private var isHovered = false
    @State private var justCopied = false
    @State private var showDeleteConfirmation = false

    var body: some View {
        HStack(spacing: 10) {

            if isSelectionMode {
                if #available(macOS 14.0, *) {
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundColor(isChecked ? .accentColor : Color.secondary.opacity(0.4))
                        .frame(width: 32, height: 32)
                        .contentTransition(.symbolEffect(.replace))
                        .animation(.spring(duration: 0.2), value: isChecked)
                } else {
                    // Fallback on earlier versions
                    Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundColor(isChecked ? .accentColor : Color.secondary.opacity(0.4))
                        .frame(width: 32, height: 32)
                        .contentTransition(.interpolate)
                        .animation(.spring(duration: 0.2), value: isChecked)
                }
            } else {
                typeIcon
            }

            contentPreview
                .contentShape(Rectangle())
                .onTapGesture {
                    if isSelectionMode { onToggleCheck() } else { triggerCopy() }
                }

            Spacer(minLength: 8)

            if !isSelectionMode {
                VStack(alignment: .trailing, spacing: 6) {
                    Text(TimeAgoFormatter.string(from: item.timestamp))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.secondary)

                    if isHovered || isKeyboardSelected {
                        HStack(spacing: 6) {
                            // Open link in browser
                            if item.contentType == .link, let url = item.linkURL {
                                Button { NSWorkspace.shared.open(url) } label: {
                                    Image(systemName: "safari")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .frame(width: 16, height: 16)
                                }
                                .buttonStyle(.plain)
                                .help("Open in browser")
                            }

                            // Show file in Finder
                            if item.contentType == .file, let stored = item.fileStoredName {
                                Button {
                                    let url = fileDirectory.appendingPathComponent(stored)
                                    NSWorkspace.shared.activateFileViewerSelecting([url])
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(.secondary)
                                        .frame(width: 16, height: 16)
                                }
                                .buttonStyle(.plain)
                                .help("Show in Finder")
                            }

                            // Copy
                            Button(action: triggerCopy) {
                                if #available(macOS 14.0, *) {
                                    Image(systemName: justCopied ? "checkmark" : "doc.on.doc")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(justCopied ? .green : .secondary)
                                        .frame(width: 16, height: 16)
                                        .contentTransition(.symbolEffect(.replace))
                                } else {
                                    // Fallback on earlier versions
                                    Image(systemName: justCopied ? "checkmark" : "doc.on.doc")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundColor(justCopied ? .green : .secondary)
                                        .frame(width: 16, height: 16)
                                        .contentTransition(.interpolate)
                                }
                            }
                            .buttonStyle(.plain)
                            .help("Copy to clipboard")

                            // Delete
                            Button { showDeleteConfirmation = true } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .frame(width: 16, height: 16)
                            }
                            .buttonStyle(.plain)
                            .help("Delete this item")
                        }
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                    }
                }
                .frame(width: 88, alignment: .trailing)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(rowBackground)
        .cornerRadius(8)
        .onLongPressGesture(minimumDuration: 0.4) {
            guard !isSelectionMode else { return }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            onLongPress()
        }
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovered = hovering
            }
        }
        .task(id: item.id) {
            if item.contentType == .image, thumbnailImage == nil { await loadThumbnail() }
        }
        .confirmationDialog("Delete this item?", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { withAnimation(.easeOut(duration: 0.2)) { onDelete() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This clipboard entry will be permanently removed.") }
    }

    // MARK: - Copy

    private func triggerCopy() {
        onCopy()
        guard !justCopied else { return }
        withAnimation(.spring(duration: 0.2)) { justCopied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.spring(duration: 0.2)) { justCopied = false }
        }
    }

    // MARK: - Type Icon

    @ViewBuilder
    private var typeIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(iconBackground)
                .frame(width: 32, height: 32)
            Image(systemName: item.contentType.icon)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(iconColor)
        }
    }

    // MARK: - Content Preview

    @ViewBuilder
    private var contentPreview: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch item.contentType {

            case .plainText, .richText:
                Text(item.previewText)
                    .font(.system(size: 13)).foregroundColor(.primary)
                    .lineLimit(2).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(item.contentType.label)
                    .font(.system(size: 10, weight: .medium)).foregroundColor(.secondary)

            case .link:
                Text(item.linkTitle ?? item.linkURLString ?? "")
                    .font(.system(size: 13)).foregroundColor(.primary)
                    .lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) {
                    if let host = item.linkHost {
                        Text(host).font(.system(size: 10, weight: .medium)).foregroundColor(iconColor)
                    }
                    if item.linkTitle == nil {
                        ProgressView().scaleEffect(0.5).frame(width: 10, height: 10)
                    }
                }

            case .file:
                Text(item.fileName ?? "File")
                    .font(.system(size: 13)).foregroundColor(.primary)
                    .lineLimit(1).truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 4) {
                    if let ext = item.fileExtension, !ext.isEmpty {
                        Text(ext.uppercased())
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(iconColor)
                            .cornerRadius(3)
                    }
                    if let path = item.textContent {
                        Text((path as NSString).deletingLastPathComponent)
                            .font(.system(size: 10)).foregroundColor(.secondary)
                            .lineLimit(1).truncationMode(.head)
                    }
                }

            case .image:
                HStack(spacing: 8) {
                    if let thumb = thumbnailImage {
                        Image(nsImage: thumb).resizable().scaledToFill()
                            .frame(width: 44, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    } else {
                        RoundedRectangle(cornerRadius: 4).fill(Color.secondary.opacity(0.15))
                            .frame(width: 44, height: 36)
                            .overlay(ProgressView().scaleEffect(0.6))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Image").font(.system(size: 13)).foregroundColor(.primary)
                        if let t = thumbnailImage {
                            Text("\(Int(t.size.width)) × \(Int(t.size.height))")
                                .font(.system(size: 10, weight: .medium)).foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Background / Colors

    @ViewBuilder
    private var rowBackground: some View {
        if isChecked           { RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.12)) }
        else if isKeyboardSelected { RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.15)) }
        else if isHovered      { RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)) }
        else                   { Color.clear }
    }

    private var iconBackground: Color {
        switch item.contentType {
        case .plainText: return Color.blue.opacity(0.12)
        case .richText:  return Color.purple.opacity(0.12)
        case .image:     return Color.green.opacity(0.12)
        case .link:      return Color.teal.opacity(0.12)
        case .file:      return Color.orange.opacity(0.12)
        }
    }

    private var iconColor: Color {
        switch item.contentType {
        case .plainText: return .blue
        case .richText:  return .purple
        case .image:     return .green
        case .link:      return .teal
        case .file:      return .orange
        }
    }

    private func loadThumbnail() async {
        let image = await Task.detached(priority: .utility) { item.loadImage(from: imageDirectory) }.value
        if let image { thumbnailImage = image.scaled(toFit: CGSize(width: 88, height: 72)) }
    }
}

// MARK: - NSImage Scaling
extension NSImage {
    func scaled(toFit maxSize: CGSize) -> NSImage {
        let ar = size.width / size.height
        var s = maxSize
        if size.width <= maxSize.width && size.height <= maxSize.height { return self }
        if size.width / maxSize.width > size.height / maxSize.height { s.height = maxSize.width / ar }
        else { s.width = maxSize.height * ar }
        let out = NSImage(size: s)
        out.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        draw(in: CGRect(origin: .zero, size: s), from: CGRect(origin: .zero, size: size), operation: .copy, fraction: 1)
        out.unlockFocus()
        return out
    }
}
