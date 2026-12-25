import AppKit
import ApplicationServices
import Foundation
import WordsmithUI

/// Connects the live `AccessibilityMonitor`, `TextReplacementEngine`, `OverlayWindowController`,
/// and `GlobalHotkeyHost` to `AppCoordinator` backed by the real Rust `wtw-ffi` engine.
@MainActor
final class LiveDaemonController {
    private let coordinator: AppCoordinator
    private let reader = SystemAccessibilityReader()
    private let monitor: AccessibilityMonitor
    private let replacer: TextReplacementEngine
    private let overlay = OverlayWindowController()
    private let ffiService: WtwFFIService
    private var hotkeys: GlobalHotkeyHost?
    private var pollTimer: Timer?
    private var lastSignature = ""
    private var lastText = ""

    init(coordinator: AppCoordinator, ffiService: WtwFFIService) {
        self.coordinator = coordinator
        self.ffiService = ffiService
        self.monitor = AccessibilityMonitor(
            reader: reader,
            router: coordinator.contextRouter,
            engine: ffiService
        )
        self.replacer = TextReplacementEngine(
            reader: reader,
            pasteboard: SystemPasteboardProvider(),
            triggerPaste: { LiveDaemonController.sendCommandV() }
        )

        self.monitor.onEvent = { [weak self] event in
            self?.handle(event)
        }
    }

    func start() {
        coordinator.refreshOllamaStatus()
        monitor.startObserving()

        hotkeys = GlobalHotkeyHost(
            onAccept: { [weak self] in self?.acceptActiveFix() },
            onRewrite: { [weak self] in self?.toggleInspector() }
        )

        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let trusted = self.coordinator.permissionService.isAccessibilityTrusted()
                if self.coordinator.accessibilityGranted != trusted {
                    self.coordinator.accessibilityGranted = trusted
                }
                guard trusted, self.coordinator.config.masterEnabled != false else { return }
                _ = self.monitor.pollNow()
            }
        }
    }

    func stop() {
        pollTimer?.invalidate()
        pollTimer = nil
        monitor.stopObserving()
        hotkeys = nil
        overlay.hideAll()
    }

    func acceptActiveFix() {
        guard let diag = coordinator.primaryDiagnostic,
              let replacement = diag.replacement,
              !lastText.isEmpty else {
            return
        }
        let start = lastText.utf16.index(lastText.utf16.startIndex, offsetBy: diag.span.utf16Start, limitedBy: lastText.utf16.endIndex)
        let end = lastText.utf16.index(lastText.utf16.startIndex, offsetBy: diag.span.utf16End, limitedBy: lastText.utf16.endIndex)
        guard let s = start, let e = end, s <= e,
              let strRange = Range(NSRange(location: lastText.utf16.distance(from: lastText.utf16.startIndex, to: s), length: lastText.utf16.distance(from: s, to: e)), in: lastText) else {
            return
        }

        var updated = lastText
        updated.replaceSubrange(strRange, with: replacement)
        let outcome = replacer.replace(expectedText: lastText, with: updated)
        if outcome == .replacedViaAccessibility || outcome == .replacedViaClipboardFallback {
            ffiService.recordSuggestionAccepted(count: 1)
            lastText = updated
            lastSignature = ""
            coordinator.applyFix(for: diag.id)
            coordinator.telemetry = ffiService.loadSnapshot()
            _ = monitor.pollNow()
        }
    }

    func toggleInspector() {
        let origin = defaultOverlayOrigin(offsetY: 96)
        if coordinator.isInspectorDrawerExpanded {
            coordinator.closeInspectorDrawer()
            overlay.hideAll()
        } else {
            coordinator.toggleInspectorDrawer()
            overlay.showInspectorDrawer(coordinator: coordinator, at: origin)
        }
    }

    private func handle(_ event: AccessibilityEvent) {
        switch event {
        case .skippedSecureField, .skippedByPrivacy:
            lastSignature = ""
            if !coordinator.diagnostics.isEmpty {
                coordinator.diagnostics = []
            }
            overlay.hideAll()

        case .linted(let bundleID, let appName, let text, let result):
            let sig = "\(bundleID)|\(text.count)|\(text.hashValue)"
            guard sig != lastSignature else { return }
            lastSignature = sig
            lastText = text

            coordinator.overlayDocumentTitle = appName
            coordinator.overlayText = text
            coordinator.diagnostics = result.diagnostics
            coordinator.lastLintLatencyMs = max(1, result.latencyUs / 1000)

            let origin = defaultOverlayOrigin(offsetY: 48)
            if !result.diagnostics.isEmpty {
                ffiService.recordSuggestionShown(count: 1)
                overlay.showStatusPill(coordinator: coordinator, at: origin)
                overlay.showSuggestionPopover(
                    coordinator: coordinator,
                    at: CGPoint(x: max(16, origin.x - 240), y: origin.y + 48)
                )
            } else {
                overlay.hideAll()
            }
        }
    }

    private func defaultOverlayOrigin(offsetY: CGFloat) -> CGPoint {
        guard let screen = NSScreen.main?.visibleFrame else {
            return CGPoint(x: 40, y: offsetY)
        }
        return CGPoint(x: screen.maxX - 210, y: screen.minY + offsetY)
    }

    nonisolated private static func sendCommandV() -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false) else {
            return false
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }
}
