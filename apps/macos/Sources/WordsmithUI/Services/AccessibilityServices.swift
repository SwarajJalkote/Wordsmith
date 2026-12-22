import AppKit
import ApplicationServices
import Foundation

// MARK: - macOS Accessibility Permission Service (T3.1)

/// Production implementation backed by `AXIsProcessTrusted` / `AXIsProcessTrustedWithOptions`.
public struct MacOSPermissionService: PermissionServiceProtocol {
    public init() {}

    public func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    public func requestAccessibilityPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
}

// MARK: - Context Router (T3.4)

public struct AppRoutingResolution: Equatable, Sendable {
    public let bundleID: String
    public let mode: AppPrivacyModeSchema
    public let packIDs: [String]
}

/// Resolves privacy tiers and active rule packs for the frontmost macOS app.
public final class ContextRouter: @unchecked Sendable {
    public private(set) var config: MacosConfigSchema
    private var temporaryPausedBundleIDs: Set<String> = []

    public init(config: MacosConfigSchema) {
        self.config = config
    }

    public func updateConfig(_ config: MacosConfigSchema) {
        self.config = config
    }

    public func setTemporarilyPaused(_ paused: Bool, bundleID: String) {
        let key = bundleID.lowercased()
        if paused {
            temporaryPausedBundleIDs.insert(key)
        } else {
            temporaryPausedBundleIDs.remove(key)
        }
    }

    public func isTemporarilyPaused(bundleID: String) -> Bool {
        temporaryPausedBundleIDs.contains(bundleID.lowercased())
    }

    public func isHardBlocked(bundleID: String) -> Bool {
        config.privacy.hardBlockedBundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
    }

    public func resolve(bundleID: String) -> AppRoutingResolution {
        if config.masterEnabled == false {
            return AppRoutingResolution(bundleID: bundleID, mode: .paused, packIDs: [])
        }

        if isHardBlocked(bundleID: bundleID) {
            return AppRoutingResolution(bundleID: bundleID, mode: .hardBlocked, packIDs: [])
        }

        let isShielded = config.privacy.shieldedBundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
        let optedIn = config.privacy.enabledShieldedBundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
        if isShielded && !optedIn {
            return AppRoutingResolution(bundleID: bundleID, mode: .shieldedPaused, packIDs: [])
        }

        let ignored = config.privacy.ignoredBundleIDs.contains { $0.caseInsensitiveCompare(bundleID) == .orderedSame }
        if ignored || isTemporarilyPaused(bundleID: bundleID) {
            return AppRoutingResolution(bundleID: bundleID, mode: .paused, packIDs: [])
        }

        var packs = config.routing.apps[bundleID] ?? config.routing.defaultPacks
        if !packs.contains("general") && !config.disabledPacks.contains("general") {
            packs.insert("general", at: 0)
        }
        packs.removeAll { config.disabledPacks.contains($0) }
        return AppRoutingResolution(bundleID: bundleID, mode: .active, packIDs: packs)
    }

    /// Toggles pause state for an app; hard-blocked apps always remain locked.
    @discardableResult
    public func togglePause(for bundleID: String) -> AppPrivacyModeSchema {
        guard !isHardBlocked(bundleID: bundleID) else { return .hardBlocked }
        let nextPaused = !isTemporarilyPaused(bundleID: bundleID)
        setTemporarilyPaused(nextPaused, bundleID: bundleID)
        return resolve(bundleID: bundleID).mode
    }
}

// MARK: - Accessibility Snapshot & Monitor (T3.2)

public struct TextFieldSnapshot: Equatable, Sendable {
    public let bundleID: String
    public let appName: String
    public let text: String
    public let isSecureField: Bool
    public let focusedBounds: CGRect

    public init(
        bundleID: String,
        appName: String,
        text: String,
        isSecureField: Bool,
        focusedBounds: CGRect = .zero
    ) {
        self.bundleID = bundleID
        self.appName = appName
        self.text = text
        self.isSecureField = isSecureField
        self.focusedBounds = focusedBounds
    }
}

public protocol AccessibilityReading: AnyObject, Sendable {
    func readFocusedTextField() -> TextFieldSnapshot?
    func replaceFocusedText(expectedText: String, with newText: String) -> Bool
}

/// Live macOS Accessibility API reader/writer (`AXUIElement`).
public final class SystemAccessibilityReader: AccessibilityReading, @unchecked Sendable {
    public init() {}

    public func readFocusedTextField() -> TextFieldSnapshot? {
        guard AXIsProcessTrusted(),
              let frontmost = NSWorkspace.shared.frontmostApplication,
              let bundleID = frontmost.bundleIdentifier else {
            return nil
        }

        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedElement = focusedRef else {
            return nil
        }
        let axElement = focusedElement as! AXUIElement

        let isSecure = isSecureTextElement(axElement)
        if isSecure {
            return TextFieldSnapshot(
                bundleID: bundleID,
                appName: frontmost.localizedName ?? bundleID,
                text: "",
                isSecureField: true
            )
        }

        var valueRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axElement, kAXValueAttribute as CFString, &valueRef) == .success,
              let text = valueRef as? String else {
            return nil
        }

        return TextFieldSnapshot(
            bundleID: bundleID,
            appName: frontmost.localizedName ?? bundleID,
            text: text,
            isSecureField: false,
            focusedBounds: .zero
        )
    }

    public func replaceFocusedText(expectedText: String, with newText: String) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focusedRef) == .success,
              let focusedElement = focusedRef else {
            return false
        }
        let axElement = focusedElement as! AXUIElement
        if isSecureTextElement(axElement) { return false }

        var currentRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(axElement, kAXValueAttribute as CFString, &currentRef) == .success,
              let currentText = currentRef as? String,
              currentText == expectedText else {
            return false
        }

        return AXUIElementSetAttributeValue(
            axElement,
            kAXValueAttribute as CFString,
            newText as CFTypeRef
        ) == .success
    }

    private func isSecureTextElement(_ element: AXUIElement) -> Bool {
        var subroleRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subroleRef) == .success,
           let subrole = subroleRef as? String,
           subrole == "AXSecureTextField" {
            return true
        }
        return false
    }
}

public enum AccessibilityEvent: Equatable, Sendable {
    case linted(bundleID: String, appName: String, text: String, result: LintResultSchema)
    case skippedSecureField(bundleID: String)
    case skippedByPrivacy(bundleID: String, mode: AppPrivacyModeSchema)
}

/// Debounced focus/text monitor enforcing privacy tiers and `AXSecureTextField` protection.
@MainActor
public final class AccessibilityMonitor {
    private let reader: any AccessibilityReading
    private let router: ContextRouter
    private let engine: any EngineServiceProtocol
    private var debounceWorkItem: DispatchWorkItem?
    private var workspaceObserver: NSObjectProtocol?

    public var onEvent: ((AccessibilityEvent) -> Void)?

    public init(
        reader: any AccessibilityReading,
        router: ContextRouter,
        engine: any EngineServiceProtocol
    ) {
        self.reader = reader
        self.router = router
        self.engine = engine
    }

    public func startObserving() {
        stopObserving()
        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.schedulePoll()
            }
        }
    }

    public func stopObserving() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        if let observer = workspaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            workspaceObserver = nil
        }
    }

    public func schedulePoll() {
        debounceWorkItem?.cancel()
        let delayMs = max(50, router.config.overlay.debounceMs)
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                _ = self?.pollNow()
            }
        }
        debounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(delayMs)), execute: work)
    }

    /// Runs a single synchronous inspection cycle (exposed for deterministic unit tests).
    @discardableResult
    public func pollNow() -> AccessibilityEvent? {
        guard let snapshot = reader.readFocusedTextField() else { return nil }

        if snapshot.isSecureField {
            let event = AccessibilityEvent.skippedSecureField(bundleID: snapshot.bundleID)
            onEvent?(event)
            return event
        }

        let resolution = router.resolve(bundleID: snapshot.bundleID)
        guard resolution.mode == .active else {
            let event = AccessibilityEvent.skippedByPrivacy(bundleID: snapshot.bundleID, mode: resolution.mode)
            onEvent?(event)
            return event
        }

        let result = engine.lint(text: snapshot.text, packIDs: resolution.packIDs)
        let event = AccessibilityEvent.linted(
            bundleID: snapshot.bundleID,
            appName: snapshot.appName,
            text: snapshot.text,
            result: result
        )
        onEvent?(event)
        return event
    }
}

// MARK: - Reliable Text Replacement Engine with Stale-Text Guard (T3.3)

public protocol PasteboardProviding: AnyObject, Sendable {
    func readString() -> String?
    func writeString(_ value: String)
    func clear()
}

public final class SystemPasteboardProvider: PasteboardProviding, @unchecked Sendable {
    public init() {}
    public func readString() -> String? { NSPasteboard.general.string(forType: .string) }
    public func writeString(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
    }
    public func clear() { NSPasteboard.general.clearContents() }
}

public enum ReplacementOutcome: Equatable, Sendable {
    case replacedViaAccessibility
    case replacedViaClipboardFallback
    case abortedStaleText
    case abortedSecureField
    case failed
}

/// Applies text fixes safely via `AXUIElementSetAttributeValue`, falling back to an
/// atomic clipboard-preserving paste when Electron/Chromium/web hosts reject direct writes.
public final class TextReplacementEngine: @unchecked Sendable {
    private let reader: any AccessibilityReading
    private let pasteboard: any PasteboardProviding
    private let triggerPaste: @Sendable () -> Bool

    public init(
        reader: any AccessibilityReading,
        pasteboard: any PasteboardProviding = SystemPasteboardProvider(),
        triggerPaste: @escaping @Sendable () -> Bool = { false }
    ) {
        self.reader = reader
        self.pasteboard = pasteboard
        self.triggerPaste = triggerPaste
    }

    public func replace(expectedText: String, with newText: String) -> ReplacementOutcome {
        guard let current = reader.readFocusedTextField() else { return .failed }
        if current.isSecureField { return .abortedSecureField }
        guard current.text == expectedText else { return .abortedStaleText }

        if reader.replaceFocusedText(expectedText: expectedText, with: newText) {
            return .replacedViaAccessibility
        }

        // Atomic clipboard-preserving fallback
        let savedClipboard = pasteboard.readString()
        pasteboard.writeString(newText)
        let pasted = triggerPaste()
        if let savedClipboard {
            pasteboard.writeString(savedClipboard)
        } else {
            pasteboard.clear()
        }
        return pasted ? .replacedViaClipboardFallback : .failed
    }
}
