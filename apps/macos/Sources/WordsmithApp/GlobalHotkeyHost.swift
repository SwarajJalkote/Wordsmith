import Carbon.HIToolbox
import Foundation

/// Registers system-wide macOS hotkeys via Carbon `RegisterEventHotKey`:
/// - `Ctrl+Space` (accept active suggestion without stealing focus)
/// - `Cmd+Shift+K` (toggle floating inspector / rewrite panel)
@MainActor
final class GlobalHotkeyHost {
    private static let signature: OSType = 0x57545748 // 'WTWH'
    private static let acceptHotKeyID: UInt32 = 1
    private static let rewriteHotKeyID: UInt32 = 2

    private var acceptRef: EventHotKeyRef?
    private var rewriteRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let onAccept: () -> Void
    private let onRewrite: () -> Void

    private static weak var sharedTarget: GlobalHotkeyHost?

    init(onAccept: @escaping () -> Void, onRewrite: @escaping () -> Void) {
        self.onAccept = onAccept
        self.onRewrite = onRewrite
        GlobalHotkeyHost.sharedTarget = self
        installHandler()
        registerHotKeys()
    }

    deinit {
        if let acceptRef { UnregisterEventHotKey(acceptRef) }
        if let rewriteRef { UnregisterEventHotKey(rewriteRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }

    private func installHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let callback: EventHandlerUPP = { _, event, _ in
            guard let event else { return noErr }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr, hotKeyID.signature == GlobalHotkeyHost.signature else {
                return noErr
            }
            Task { @MainActor in
                switch hotKeyID.id {
                case GlobalHotkeyHost.acceptHotKeyID:
                    GlobalHotkeyHost.sharedTarget?.onAccept()
                case GlobalHotkeyHost.rewriteHotKeyID:
                    GlobalHotkeyHost.sharedTarget?.onRewrite()
                default:
                    break
                }
            }
            return noErr
        }
        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventSpec,
            nil,
            &handlerRef
        )
    }

    private func registerHotKeys() {
        let acceptID = EventHotKeyID(signature: Self.signature, id: Self.acceptHotKeyID)
        RegisterEventHotKey(
            UInt32(kVK_Space),
            UInt32(controlKey),
            acceptID,
            GetApplicationEventTarget(),
            0,
            &acceptRef
        )

        let rewriteID = EventHotKeyID(signature: Self.signature, id: Self.rewriteHotKeyID)
        RegisterEventHotKey(
            UInt32(kVK_ANSI_K),
            UInt32(cmdKey | shiftKey),
            rewriteID,
            GetApplicationEventTarget(),
            0,
            &rewriteRef
        )
    }
}
