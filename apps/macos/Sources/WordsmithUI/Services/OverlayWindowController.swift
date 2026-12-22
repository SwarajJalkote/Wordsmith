import AppKit
import SwiftUI

/// Manages non-activating floating `NSPanel` windows for live overlays (`T3.5`).
/// Never steals focus from the host editor (Notes, Mail, Slack, VS Code, Chrome).
@MainActor
public final class OverlayWindowController {
    private var statusPillPanel: NSPanel?
    private var popoverPanel: NSPanel?
    private var inspectorPanel: NSPanel?
    private var underlinePanel: NSPanel?

    public init() {}

    public func showStatusPill(coordinator: AppCoordinator, at origin: CGPoint) {
        let panel = statusPillPanel ?? makeFloatingPanel(interactive: true)
        panel.contentView = NSHostingView(rootView: StatusPillView(coordinator: coordinator))
        panel.setContentSize(CGSize(width: 180, height: 40))
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        statusPillPanel = panel
    }

    public func showSuggestionPopover(coordinator: AppCoordinator, at origin: CGPoint) {
        let panel = popoverPanel ?? makeFloatingPanel(interactive: true)
        panel.contentView = NSHostingView(rootView: SuggestionPopoverView(coordinator: coordinator))
        panel.setContentSize(CGSize(width: DesignTokens.Layout.suggestionPopoverWidth, height: 210))
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        popoverPanel = panel
    }

    public func showInspectorDrawer(coordinator: AppCoordinator, at origin: CGPoint) {
        let panel = inspectorPanel ?? makeFloatingPanel(interactive: true)
        panel.contentView = NSHostingView(rootView: IssueInspectorDrawerView(coordinator: coordinator))
        panel.setContentSize(CGSize(width: DesignTokens.Layout.inspectorDrawerWidth, height: 520))
        panel.setFrameOrigin(origin)
        panel.orderFrontRegardless()
        inspectorPanel = panel
    }

    /// Click-through panel for best-effort inline underlines rendered over host editor rects.
    public func showClickThroughUnderline(frame: CGRect, category: CategorySchema) {
        let panel = underlinePanel ?? makeFloatingPanel(interactive: false)
        let color = DesignTokens.Colors.forCategory(category)
        panel.contentView = NSHostingView(
            rootView: Rectangle()
                .fill(color)
                .frame(height: 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        )
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        underlinePanel = panel
    }

    public func hideAll() {
        [statusPillPanel, popoverPanel, inspectorPanel, underlinePanel].forEach { $0?.orderOut(nil) }
    }

    private func makeFloatingPanel(interactive: Bool) -> NSPanel {
        let panel = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: 200, height: 60),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = interactive
        panel.ignoresMouseEvents = !interactive
        panel.hidesOnDeactivate = false
        return panel
    }
}
