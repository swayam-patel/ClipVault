// MARK: - GlobalShortcutManager.swift

import Foundation
import AppKit
import Carbon

final class GlobalShortcutManager {

    private let targetKeyCode: CGKeyCode = 9  // 'V'
    private let targetModifiers: CGEventFlags = [.maskCommand, .maskShift]

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    var onShortcutTriggered: (() -> Void)?

    func start() {
        let options: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as NSString: true]
        guard AXIsProcessTrustedWithOptions(options) else {
            print("[GlobalShortcutManager] Accessibility permission not granted yet.")
            return
        }
        setupEventTap()
    }

    func stop() {
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let src = runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes) }
        eventTap = nil
        runLoopSource = nil
    }

    private func setupEventTap() {
        let selfPtr = Unmanaged.passRetained(self)
        let cb: CGEventTapCallBack = { _, type, event, info in
            guard let info else { return Unmanaged.passRetained(event) }
            return Unmanaged<GlobalShortcutManager>.fromOpaque(info)
                .takeUnretainedValue()
                .handleEvent(type: type, event: event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(1 << CGEventType.keyDown.rawValue),
            callback: cb, userInfo: selfPtr.toOpaque()) else {
            print("[GlobalShortcutManager] Failed to create event tap.")
            selfPtr.release(); return
        }
        eventTap = tap
        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        runLoopSource = src
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        guard type == .keyDown else { return Unmanaged.passRetained(event) }
        let key   = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        if key == targetKeyCode && flags == targetModifiers {
            DispatchQueue.main.async { self.onShortcutTriggered?() }
            return nil
        }
        return Unmanaged.passRetained(event)
    }
}
