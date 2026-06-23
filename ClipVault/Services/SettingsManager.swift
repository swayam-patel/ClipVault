// MARK: - SettingsManager.swift

import Foundation
import Combine
import ServiceManagement

private enum SettingsKey: String {
    case maxHistorySize        = "maxHistorySize"
    case storeImages           = "storeImages"
    case storeFiles            = "storeFiles"
    case maxFileSizeMB         = "maxFileSizeMB"
    case launchAtLogin         = "launchAtLogin"
    case isVaultingEnabled     = "isVaultingEnabled"
    case fetchLinkTitles       = "fetchLinkTitles"
}

final class SettingsManager: ObservableObject {

    static let shared = SettingsManager()

    @Published var maxHistorySize: Int {
        didSet { UserDefaults.standard.set(maxHistorySize, forKey: SettingsKey.maxHistorySize.rawValue) }
    }
    @Published var storeImages: Bool {
        didSet { UserDefaults.standard.set(storeImages, forKey: SettingsKey.storeImages.rawValue) }
    }
    /// Whether to copy files into the vault when they are copied to the clipboard.
    @Published var storeFiles: Bool {
        didSet { UserDefaults.standard.set(storeFiles, forKey: SettingsKey.storeFiles.rawValue) }
    }
    /// Maximum file size to vault, in megabytes (default 25 MB).
    @Published var maxFileSizeMB: Int {
        didSet { UserDefaults.standard.set(maxFileSizeMB, forKey: SettingsKey.maxFileSizeMB.rawValue) }
    }
    @Published var launchAtLogin: Bool {
        didSet {
            UserDefaults.standard.set(launchAtLogin, forKey: SettingsKey.launchAtLogin.rawValue)
            applyLaunchAtLogin(launchAtLogin)
        }
    }
    @Published var isVaultingEnabled: Bool {
        didSet { UserDefaults.standard.set(isVaultingEnabled, forKey: SettingsKey.isVaultingEnabled.rawValue) }
    }
    @Published var fetchLinkTitles: Bool {
        didSet { UserDefaults.standard.set(fetchLinkTitles, forKey: SettingsKey.fetchLinkTitles.rawValue) }
    }

    var maxFileSizeBytes: Int { maxFileSizeMB * 1024 * 1024 }

    private init() {
        UserDefaults.standard.register(defaults: [
            SettingsKey.maxHistorySize.rawValue:    200,
            SettingsKey.storeImages.rawValue:       true,
            SettingsKey.storeFiles.rawValue:        true,
            SettingsKey.maxFileSizeMB.rawValue:     25,
            SettingsKey.launchAtLogin.rawValue:     false,
            SettingsKey.isVaultingEnabled.rawValue: true,
            SettingsKey.fetchLinkTitles.rawValue:   true
        ])
        self.maxHistorySize    = UserDefaults.standard.integer(forKey: SettingsKey.maxHistorySize.rawValue)
        self.storeImages       = UserDefaults.standard.bool(forKey: SettingsKey.storeImages.rawValue)
        self.storeFiles        = UserDefaults.standard.bool(forKey: SettingsKey.storeFiles.rawValue)
        self.maxFileSizeMB     = UserDefaults.standard.integer(forKey: SettingsKey.maxFileSizeMB.rawValue)
        self.launchAtLogin     = UserDefaults.standard.bool(forKey: SettingsKey.launchAtLogin.rawValue)
        self.isVaultingEnabled = UserDefaults.standard.bool(forKey: SettingsKey.isVaultingEnabled.rawValue)
        self.fetchLinkTitles   = UserDefaults.standard.bool(forKey: SettingsKey.fetchLinkTitles.rawValue)
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        if #available(macOS 13.0, *) {
            do {
                if enabled { try SMAppService.mainApp.register() }
                else        { try SMAppService.mainApp.unregister() }
            } catch {
                print("[SettingsManager] Launch at login error: \(error)")
            }
        }
    }
}
