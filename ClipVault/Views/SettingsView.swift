// MARK: - SettingsView.swift

import SwiftUI

struct SettingsView: View {

    @ObservedObject var settings: SettingsManager
    @ObservedObject var viewModel: ClipboardViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var showClearConfirmation = false
    private let historySizeOptions = [50, 100, 200, 500, 1000]
    private let fileSizeOptions    = [5, 10, 25, 50, 100]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings").font(.headline)
                Spacer()
                Button("Done") { dismiss() }.buttonStyle(.borderedProminent).controlSize(.small)
            }
            .padding()

            Divider()

            Form {
                // Monitoring
                Section {
                    Toggle(isOn: $settings.isVaultingEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable vaulting")
                            Text(settings.isVaultingEnabled
                                 ? "Clipboard changes are being captured."
                                 : "Clipboard monitoring is paused.")
                                .font(.caption)
                                .foregroundColor(settings.isVaultingEnabled ? .secondary : .orange)
                        }
                    }
                    .tint(settings.isVaultingEnabled ? .accentColor : .orange)
                } header: { sectionHeader("Monitoring") }

                // History
                Section {
                    Picker("Max history size", selection: $settings.maxHistorySize) {
                        ForEach(historySizeOptions, id: \.self) { Text("\($0) items").tag($0) }
                    }
                    Toggle("Store image copies", isOn: $settings.storeImages)
                } header: { sectionHeader("History") }

                // Files
                Section {
                    Toggle(isOn: $settings.storeFiles) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Store copied files")
                            Text(settings.storeFiles
                                 ? "Files copied to the clipboard are vaulted locally."
                                 : "File copies are ignored.")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                    if settings.storeFiles {
                        Picker("Max file size", selection: $settings.maxFileSizeMB) {
                            ForEach(fileSizeOptions, id: \.self) { Text("\($0) MB").tag($0) }
                        }
                    }
                } header: { sectionHeader("Files") }

                // Links
                Section {
                    Toggle(isOn: $settings.fetchLinkTitles) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Fetch link titles")
                            Text(settings.fetchLinkTitles
                                 ? "Page titles are fetched in the background."
                                 : "Only the URL is stored — no network requests.")
                                .font(.caption).foregroundColor(.secondary)
                        }
                    }
                } header: { sectionHeader("Links") }

                // System
                Section {
                    Toggle("Launch at login", isOn: $settings.launchAtLogin)
                } header: { sectionHeader("System") }

                // Data
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Clear all history").foregroundColor(.red)
                            Text("\(viewModel.history.count) items stored")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Clear All") { showClearConfirmation = true }
                            .foregroundColor(.red).buttonStyle(.bordered).controlSize(.small)
                    }
                } header: { sectionHeader("Data") }

                // Shortcut
                Section {
                    HStack {
                        Text("Show / hide window")
                        Spacer()
                        Text("⌘ ⇧ V")
                            .font(.system(size: 12, design: .monospaced))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Color.secondary.opacity(0.15))
                            .cornerRadius(4)
                    }
                } header: { sectionHeader("Keyboard Shortcut") }
            }
            .formStyle(.grouped)
        }
        .frame(width: 380)
        .confirmationDialog("Clear all clipboard history?",
                            isPresented: $showClearConfirmation, titleVisibility: .visible) {
            Button("Clear All", role: .destructive) { viewModel.clearAll(); dismiss() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("This action cannot be undone.") }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title).font(.subheadline).fontWeight(.semibold).foregroundColor(.secondary)
    }
}
