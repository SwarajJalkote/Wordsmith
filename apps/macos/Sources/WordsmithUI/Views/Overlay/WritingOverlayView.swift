import SwiftUI

/// Full Writing Overlay — Expanded Issue Inspector canvas (`uxpilot/uxpilot_code.html`, Section 2.1).
public struct WritingOverlayView: View {
    @ObservedObject public var coordinator: AppCoordinator
    public let hostAppName: String

    public init(coordinator: AppCoordinator, hostAppName: String = WritingOverlaySample.hostAppName) {
        self.coordinator = coordinator
        self.hostAppName = hostAppName
    }

    public var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    DesignTokens.Colors.canvasStart,
                    DesignTokens.Colors.canvasMid,
                    DesignTokens.Colors.canvasEnd
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                topStatusStrip

                HStack(alignment: .top, spacing: 24) {
                    hostEditorCard
                        .frame(maxWidth: .infinity)

                    if coordinator.isInspectorDrawerExpanded {
                        IssueInspectorDrawerView(coordinator: coordinator)
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 36)
                .padding(.top, 36)
                .padding(.bottom, 24)
                .frame(maxWidth: 1280)

                Spacer(minLength: 16)

                privacyFooter
                    .padding(.bottom, 24)
            }
        }
        .overlay {
            shortcutHandlers
        }
        .animation(.easeInOut(duration: 0.2), value: coordinator.selectedIssueID)
        .animation(.easeInOut(duration: 0.2), value: coordinator.isInspectorDrawerExpanded)
    }

    // MARK: - Top Menu Strip (`#header`)

    private var topStatusStrip: some View {
        HStack {
            HStack(spacing: 18) {
                Image(systemName: "apple.logo")
                    .font(.system(size: 13))
                Text(hostAppName)
                    .font(.system(size: 13, weight: .semibold))
                ForEach(["File", "Edit", "Format", "Window"], id: \.self) { item in
                    Text(item)
                        .font(.system(size: 13))
                        .foregroundStyle(DesignTokens.Colors.ink.opacity(0.85))
                }
            }
            Spacer()
            HStack(spacing: 16) {
                MenuBarLocalChipView()
                if !coordinator.isInspectorDrawerExpanded {
                    StatusPillView(coordinator: coordinator)
                }
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 36)
        .background(DesignTokens.Colors.surface.opacity(0.65))
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Divider().background(DesignTokens.Colors.border.opacity(0.7))
        }
    }

    // MARK: - Host Window (`#host-window`)

    private var hostEditorCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Window title bar
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Circle().fill(DesignTokens.Colors.trafficClose).frame(width: 12, height: 12)
                    Circle().fill(DesignTokens.Colors.trafficMinimize).frame(width: 12, height: 12)
                    Circle().fill(DesignTokens.Colors.trafficZoom).frame(width: 12, height: 12)
                }
                Spacer()
                Text(coordinator.overlayDocumentTitle.isEmpty ? "Untitled" : coordinator.overlayDocumentTitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.textSecondary)
                Spacer()
                // Balance traffic lights width
                Color.clear.frame(width: 52, height: 12)
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(DesignTokens.Colors.surfaceSubtle)
            .overlay(alignment: .bottom) {
                Divider().background(DesignTokens.Colors.border)
            }

            // Document body with inline underlines and anchored popover
            VStack(alignment: .leading, spacing: 16) {
                if !coordinator.overlayRecipientLine.isEmpty {
                    Text(coordinator.overlayRecipientLine)
                        .font(.system(size: 14))
                        .foregroundStyle(DesignTokens.Colors.textMuted)
                }

                InlineHighlightedDocumentView(
                    text: coordinator.overlayText,
                    diagnostics: coordinator.diagnostics,
                    selectedIssueID: coordinator.selectedIssueID,
                    hoveredIssueID: coordinator.hoveredIssueID,
                    onSelectIssue: { id in coordinator.selectIssue(id: id) },
                    onHoverIssue: { id in coordinator.setHoveredIssue(id: id) }
                )
            }
            .padding(.horizontal, 48)
            .padding(.vertical, 32)
            .frame(maxWidth: .infinity, minHeight: 380, alignment: .topLeading)
            .background(DesignTokens.Colors.surface)
            .coordinateSpace(name: "overlayBody")
            .onPreferenceChange(IssueAnchorPreferenceKey.self) { anchors in
                coordinator.updateOverlayAnchorFrames(anchors)
            }
            .overlay(alignment: .topLeading) {
                if let diag = coordinator.selectedDiagnostic {
                    let anchorFrame = coordinator.activeAnchorFrame()
                    let xOffset = max(24, min(anchorFrame.minX, 340))
                    let yOffset = anchorFrame == .zero ? 150 : anchorFrame.maxY + 10
                    InspectorPopoverView(
                        diagnostic: diag,
                        latencyMs: coordinator.lastLintLatencyMs,
                        onAccept: { coordinator.applySelectedFix() },
                        onDismiss: { coordinator.handleOverlayEscape() }
                    )
                    .offset(x: xOffset, y: yOffset)
                    .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .topLeading)))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(DesignTokens.Colors.border, lineWidth: 1)
        )
        .shadow(color: DesignTokens.Colors.ink.opacity(0.12), radius: 24, x: 0, y: 12)
    }

    // MARK: - Bottom Privacy Footer (`#footer`)

    private var privacyFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 12))
                .foregroundStyle(DesignTokens.Colors.success)
            Text("Text never leaves this Mac. No network requests.")
                .font(.system(size: 12))
                .foregroundStyle(DesignTokens.Colors.textMuted)
        }
    }

    // MARK: - Scoped Keyboard Shortcuts

    private var shortcutHandlers: some View {
        Group {
            Button("") { coordinator.applySelectedFix() }
                .keyboardShortcut(.return, modifiers: [.command])
            Button("") { coordinator.acceptAllFixes() }
                .keyboardShortcut("a", modifiers: [.option, .command])
            Button("") { coordinator.handleOverlayEscape() }
                .keyboardShortcut(.cancelAction)
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}

// MARK: - Anchor Tracking for Bidirectional Popover Repositioning

public struct IssueAnchorPreferenceKey: PreferenceKey {
    public static var defaultValue: [String: CGRect] = [:]

    public static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

// MARK: - Inline Underlined Document Renderer

/// Splits plain text into paragraphs and interactive highlighted runs using UTF-8 byte spans.
public struct InlineHighlightedDocumentView: View {
    public let text: String
    public let diagnostics: [DiagnosticSchema]
    public let selectedIssueID: String?
    public let hoveredIssueID: String?
    public let onSelectIssue: (String) -> Void
    public let onHoverIssue: (String?) -> Void

    public init(
        text: String,
        diagnostics: [DiagnosticSchema],
        selectedIssueID: String?,
        hoveredIssueID: String?,
        onSelectIssue: @escaping (String) -> Void,
        onHoverIssue: @escaping (String?) -> Void
    ) {
        self.text = text
        self.diagnostics = diagnostics
        self.selectedIssueID = selectedIssueID
        self.hoveredIssueID = hoveredIssueID
        self.onSelectIssue = onSelectIssue
        self.onHoverIssue = onHoverIssue
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(paragraphRanges().enumerated()), id: \.offset) { _, paragraph in
                let segments = InlineTextSegment.build(
                    in: text,
                    paragraphRange: paragraph,
                    diagnostics: diagnostics
                )
                OverlayFlowLayout(horizontalSpacing: 0, verticalSpacing: 6) {
                    ForEach(segments) { segment in
                        if let diag = segment.diagnostic {
                            InlineDiagnosticSpanView(
                                text: segment.text,
                                diagnostic: diag,
                                isActive: selectedIssueID == diag.id,
                                isHovered: hoveredIssueID == diag.id,
                                onSelect: { onSelectIssue(diag.id) },
                                onHoverChange: { hovering in
                                    if hovering {
                                        onHoverIssue(diag.id)
                                    } else if hoveredIssueID == diag.id {
                                        onHoverIssue(nil)
                                    }
                                }
                            )
                        } else {
                            ForEach(Array(tokenizeKeepingSpaces(segment.text).enumerated()), id: \.offset) { _, token in
                                Text(token)
                                    .font(.system(size: 16))
                                    .foregroundStyle(DesignTokens.Colors.ink)
                                    .frame(height: 28, alignment: .center)
                            }
                        }
                    }
                }
            }
        }
    }

    private func paragraphRanges() -> [Range<Int>] {
        let utf8 = Array(text.utf8)
        var ranges: [Range<Int>] = []
        var start = 0
        var i = 0
        while i < utf8.count {
            if utf8[i] == 10 { // '\n'
                if start < i {
                    ranges.append(start..<i)
                }
                start = i + 1
            }
            i += 1
        }
        if start < utf8.count {
            ranges.append(start..<utf8.count)
        }
        return ranges
    }

    private func tokenizeKeepingSpaces(_ str: String) -> [String] {
        var result: [String] = []
        var current = ""
        for ch in str {
            current.append(ch)
            if ch == " " {
                result.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            result.append(current)
        }
        return result
    }
}

/// Interactive highlighted span with wavy (`.err`), dotted (`.clr`), or solid (style) underline.
private struct InlineDiagnosticSpanView: View {
    let text: String
    let diagnostic: DiagnosticSchema
    let isActive: Bool
    let isHovered: Bool
    let onSelect: () -> Void
    let onHoverChange: (Bool) -> Void

    private var baseColor: Color {
        DesignTokens.Colors.forCategory(diagnostic.category)
    }

    private var backgroundWash: Color {
        switch diagnostic.category {
        case .grammar:
            if isActive { return DesignTokens.Colors.error.opacity(0.14) }
            if isHovered { return DesignTokens.Colors.error.opacity(0.10) }
            return .clear
        case .clarity:
            if isActive { return DesignTokens.Colors.warning.opacity(0.18) }
            if isHovered { return DesignTokens.Colors.warning.opacity(0.14) }
            return DesignTokens.Colors.warning.opacity(0.06)
        case .style:
            if isActive { return DesignTokens.Colors.accent.opacity(0.14) }
            if isHovered { return DesignTokens.Colors.accent.opacity(0.10) }
            return DesignTokens.Colors.accent.opacity(0.04)
        }
    }

    var body: some View {
        Button(action: onSelect) {
            Text(text)
                .font(.system(size: 16))
                .foregroundStyle(DesignTokens.Colors.ink)
                .padding(.horizontal, 3)
                .frame(height: 28, alignment: .center)
                .background(backgroundWash, in: RoundedRectangle(cornerRadius: 4))
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(isActive ? baseColor.opacity(0.38) : .clear, lineWidth: 2)
                )
                .overlay(alignment: .bottom) {
                    underlineView
                        .offset(y: -1)
                }
        }
        .buttonStyle(.plain)
        .onHover(perform: onHoverChange)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: IssueAnchorPreferenceKey.self,
                    value: [diagnostic.id: proxy.frame(in: .named("overlayBody"))]
                )
            }
        )
    }

    @ViewBuilder
    private var underlineView: some View {
        switch diagnostic.category {
        case .grammar:
            WavyUnderlineShape()
                .stroke(DesignTokens.Colors.error, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .frame(height: 4)
        case .clarity:
            DottedUnderlineShape()
                .stroke(DesignTokens.Colors.warning, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 3.5]))
                .frame(height: 2)
        case .style:
            Rectangle()
                .fill(DesignTokens.Colors.accent)
                .frame(height: 1.5)
        }
    }
}

public struct InlineTextSegment: Identifiable, Equatable {
    public let id: String
    public let text: String
    public let diagnostic: DiagnosticSchema?

    public static func build(
        in fullText: String,
        paragraphRange: Range<Int>,
        diagnostics: [DiagnosticSchema]
    ) -> [InlineTextSegment] {
        let utf8 = fullText.utf8
        let sorted = diagnostics
            .filter { $0.span.byteStart >= paragraphRange.lowerBound && $0.span.byteEnd <= paragraphRange.upperBound }
            .sorted { $0.span.byteStart < $1.span.byteStart }

        var segments: [InlineTextSegment] = []
        var cursor = paragraphRange.lowerBound

        func slice(_ start: Int, _ end: Int) -> String {
            let s = utf8.index(utf8.startIndex, offsetBy: start)
            let e = utf8.index(utf8.startIndex, offsetBy: end)
            return String(decoding: utf8[s..<e], as: UTF8.self)
        }

        for diag in sorted {
            guard diag.span.byteStart >= cursor, diag.span.byteEnd <= paragraphRange.upperBound else { continue }
            if diag.span.byteStart > cursor {
                segments.append(
                    InlineTextSegment(
                        id: "plain-\(cursor)-\(diag.span.byteStart)",
                        text: slice(cursor, diag.span.byteStart),
                        diagnostic: nil
                    )
                )
            }
            segments.append(
                InlineTextSegment(
                    id: "diag-\(diag.id)",
                    text: slice(diag.span.byteStart, diag.span.byteEnd),
                    diagnostic: diag
                )
            )
            cursor = diag.span.byteEnd
        }

        if cursor < paragraphRange.upperBound {
            segments.append(
                InlineTextSegment(
                    id: "plain-\(cursor)-\(paragraphRange.upperBound)",
                    text: slice(cursor, paragraphRange.upperBound),
                    diagnostic: nil
                )
            )
        }

        return segments
    }
}

// MARK: - Custom Underline Shapes

public struct WavyUnderlineShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        let wavelength: CGFloat = 6
        let amplitude: CGFloat = 1.5
        let midY = rect.midY
        path.move(to: CGPoint(x: rect.minX, y: midY))

        var x = rect.minX
        var up = true
        while x < rect.maxX {
            let nextX = min(x + wavelength / 2, rect.maxX)
            let controlX = (x + nextX) / 2
            let controlY = up ? midY - amplitude : midY + amplitude
            path.addQuadCurve(to: CGPoint(x: nextX, y: midY), control: CGPoint(x: controlX, y: controlY))
            x = nextX
            up.toggle()
        }
        return path
    }
}

public struct DottedUnderlineShape: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

// MARK: - Simple Flow Layout for Inline Text Runs

private struct OverlayFlowLayout: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var usedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            usedWidth = max(usedWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
        return CGSize(width: usedWidth, height: currentY + lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > bounds.maxX && currentX > bounds.minX {
                currentX = bounds.minX
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(size)
            )
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
