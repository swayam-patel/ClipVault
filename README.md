# ClipVault 📋

A native, privacy-focused macOS clipboard history manager built with SwiftUI.

---

## What's New

### v1.3 — Links
- **Link type** — URLs detected from `.URL` pasteboard type and plain text, stored as a distinct type with teal icon
- **Async title fetch** — page `<title>` fetched in background after storing; spinner shows while loading
- **Search links** — searches both URL string and fetched title
- **Open in browser** — Safari button on link rows opens URL directly
- **Fetch titles toggle** — Settings → Links → "Fetch link titles" (disable for zero network activity)

### v1.2 — Multi-select & Vaulting
- Long-press any row to enter selection mode; tap to check/uncheck; bulk delete with confirmation
- Vaulting toggle in Settings pauses capture without clearing history

### v1.1 — Polish
- Separate Copy / Delete buttons per row; copy shows ✓ tick for 1.5 s
- Delete asks for confirmation before removing
- Window stays open after copying
- Duplicate text/links bubble to top with fresh timestamp instead of creating a new entry

---

## Requirements

| | |
|---|---|
| macOS | 13.0 Ventura or later |
| Xcode | 15.0 or later |
| Swift | 5.9 or later |

---

## Setup

```bash
# 1. Open project
open ClipVault.xcodeproj

# 2. Set your signing team (Signing & Capabilities tab)

# 3. Run
⌘R
```

Grant **Accessibility** access on first launch for the global `⌘⇧V` shortcut:  
System Settings → Privacy & Security → Accessibility → Enable ClipVault

---

## Usage

| Action | How |
|---|---|
| Show window | `⌘⇧V` from anywhere |
| Copy item | Click row or ↩ |
| Open link | Hover → Safari icon |
| Delete item | Hover → trash icon (confirms) |
| Bulk delete | Long-press → select → Delete |
| Search | Type in search bar |
| Clear search | Esc |
| Settings | ⚙️ icon |

---

## Architecture

```
ClipVault/
├── ClipVaultApp.swift              # Entry point, AppDelegate, DI wiring
├── Models/
│   └── HistoryItem.swift           # Data model (text / richText / image / link)
├── Services/
│   ├── ClipboardMonitor.swift      # NSPasteboard polling, URL detection
│   ├── ClipboardStore.swift        # SQLite persistence + image files
│   ├── SettingsManager.swift       # UserDefaults-backed preferences
│   └── GlobalShortcutManager.swift # CGEventTap global hotkey
├── ViewModels/
│   └── ClipboardViewModel.swift    # State, dedup, trim, title fetch, search
├── Views/
│   ├── MainHistoryView.swift
│   ├── ClipboardItemRow.swift
│   ├── SearchBar.swift
│   ├── EmptyStateView.swift
│   └── SettingsView.swift
└── Utilities/
    └── TimeAgoFormatter.swift
```

### Trim logic

Items are trimmed *before* inserting a new entry, so the array never
momentarily exceeds the configured limit. On launch, `enforceLimitNow()`
also trims in case the setting was reduced between sessions.

---

## Storage

```
~/Library/Application Support/ClipVault/
├── history.sqlite
└── Images/
    └── *.png
```

---

## Privacy

- Everything stored locally
- Network requests only for link title fetching (opt-out in Settings)
- No analytics, no telemetry, no third-party dependencies
