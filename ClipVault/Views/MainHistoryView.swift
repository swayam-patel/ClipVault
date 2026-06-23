// MARK: - MainHistoryView.swift

import SwiftUI

struct MainHistoryView: View {

    @ObservedObject var viewModel: ClipboardViewModel
    @State private var showSettings = false
    @State private var showBulkDeleteConfirmation = false

    var body: some View {
        if #available(macOS 14.0, *) {
            VStack(spacing: 0) {
                toolbar
                if viewModel.isSelectionMode { selectionBanner }
                Divider()
                if viewModel.isEmpty { EmptyStateView(isSearchActive: viewModel.isSearchActive) }
                else { historyList }
                Divider()
                statusBar
            }
            .background(Color(NSColor.windowBackgroundColor))
            .sheet(isPresented: $showSettings) {
                SettingsView(settings: viewModel.settings, viewModel: viewModel)
            }
            .onKeyPress(.upArrow)   { viewModel.selectPrevious(); return .handled }
            .onKeyPress(.downArrow) { viewModel.selectNext();     return .handled }
            .onKeyPress(.return)    { viewModel.restoreSelected(); return .handled }
            .onKeyPress(.escape) {
                if viewModel.isSelectionMode    { viewModel.exitSelectionMode() }
                else if !viewModel.searchQuery.isEmpty { viewModel.searchQuery = "" }
                return .handled
            }
            .confirmationDialog(
                "Delete \(viewModel.selectedForDeletion.count) item\(viewModel.selectedForDeletion.count == 1 ? "" : "s")?",
                isPresented: $showBulkDeleteConfirmation, titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) { viewModel.deleteSelected() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("These clipboard entries will be permanently removed.") }
        } else {
            // Fallback on earlier versions
            VStack(spacing: 0) {
                toolbar
                if viewModel.isSelectionMode { selectionBanner }
                Divider()
                if viewModel.isEmpty { EmptyStateView(isSearchActive: viewModel.isSearchActive) }
                else { historyList }
                Divider()
                statusBar
            }
            .background(Color(NSColor.windowBackgroundColor))
            .sheet(isPresented: $showSettings) {
                SettingsView(settings: viewModel.settings, viewModel: viewModel)
            }
            .confirmationDialog(
                "Delete \(viewModel.selectedForDeletion.count) item\(viewModel.selectedForDeletion.count == 1 ? "" : "s")?",
                isPresented: $showBulkDeleteConfirmation, titleVisibility: .visible
            ) {
                Button("Delete", role: .destructive) { viewModel.deleteSelected() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("These clipboard entries will be permanently removed.") }

        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "clipboard.fill")
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(.accentColor)
                Text("ClipVault").font(.system(size: 15, weight: .semibold))
            }
            SearchBar(text: $viewModel.searchQuery).disabled(viewModel.isSelectionMode)
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").font(.system(size: 14)).foregroundColor(.secondary)
            }
            .buttonStyle(.plain).help("Settings")
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }

    private var selectionBanner: some View {
        HStack(spacing: 12) {
            Button("Cancel") {
                withAnimation(.easeInOut(duration: 0.2)) { viewModel.exitSelectionMode() }
            }
            .buttonStyle(.plain).foregroundColor(.accentColor)
            Spacer()
            Text(viewModel.selectedForDeletion.isEmpty ? "Tap items to select" : "\(viewModel.selectedForDeletion.count) selected")
                .font(.system(size: 12, weight: .medium)).foregroundColor(.secondary)
            Spacer()
            Button {
                if !viewModel.selectedForDeletion.isEmpty { showBulkDeleteConfirmation = true }
            } label: {
                Label("Delete", systemImage: "trash")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(viewModel.selectedForDeletion.isEmpty ? .secondary : .red)
            }
            .buttonStyle(.plain).disabled(viewModel.selectedForDeletion.isEmpty)
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(Color.orange.opacity(0.08))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var historyList: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(viewModel.displayedItems) { item in
                        ClipboardItemRow(
                            item: item,
                            isKeyboardSelected: viewModel.selectedItemID == item.id,
                            isChecked: viewModel.selectedForDeletion.contains(item.id),
                            isSelectionMode: viewModel.isSelectionMode,
                            imageDirectory: viewModel.store.imageStorageDirectory,
                            fileDirectory:  viewModel.store.fileStorageDirectory,
                            onCopy:        { viewModel.restore(item) },
                            onDelete:      { viewModel.delete(item) },
                            onLongPress:   {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    viewModel.enterSelectionMode(selecting: item.id)
                                }
                            },
                            onToggleCheck: {
                                withAnimation(.spring(duration: 0.2)) {
                                    viewModel.toggleDeletionSelection(for: item.id)
                                }
                            }
                        )
                        .id(item.id)
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
            }
            .onChange(of: viewModel.selectedItemID) { id in
                if let id { withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) } }
            }
        }
    }

    private var statusBar: some View {
        HStack {
            Text(statusText).font(.system(size: 11)).foregroundColor(.secondary)
            Spacer()
            if !viewModel.isSelectionMode {
                Text("Long-press to select  ↑↓ Navigate  ↩ Copy")
                    .font(.system(size: 10)).foregroundColor(Color.secondary.opacity(0.6))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
    }

    private var statusText: String {
        let total = viewModel.history.count
        let shown = viewModel.filteredHistory.count
        if viewModel.isSearchActive { return "\(shown) of \(total) items" }
        return "\(total) item\(total == 1 ? "" : "s")"
    }
}
