import SwiftUI
import Testing
@testable import WordsmithUI

@Suite("2.1 Writing Overlay — Full Inspector")
@MainActor
struct WritingOverlayTests {
    @Test("Sample document loads 2 Grammar, 3 Clarity, 3ms latency and selects GRM-0142")
    func sampleDocumentMatchesPrototypeSpec() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.loadWritingOverlaySample()

        #expect(coordinator.isInspectorDrawerExpanded)
        #expect(coordinator.grammarDiagnosticCount == 2)
        #expect(coordinator.clarityDiagnosticCount == 3)
        #expect(coordinator.lastLintLatencyMs == 3)
        #expect(coordinator.selectedIssueID == "GRM-0142")
        #expect(coordinator.isPopoverPresented)
        #expect(coordinator.overlayDocumentTitle == "Re: Q3 launch timeline")
    }

    @Test("Bidirectional hover and selection state stay synchronized")
    func hoverAndSelectionSync() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.loadWritingOverlaySample()

        coordinator.setHoveredIssue(id: "CLR-0310")
        #expect(coordinator.hoveredIssueID == "CLR-0310")

        coordinator.selectIssue(id: "CLR-0087")
        #expect(coordinator.selectedIssueID == "CLR-0087")
        #expect(coordinator.selectedDiagnostic?.ruleID == "CLR-0087")
        #expect(coordinator.isPopoverPresented)

        coordinator.setHoveredIssue(id: nil)
        #expect(coordinator.hoveredIssueID == nil)
    }

    @Test("Applying a fix updates overlay text and shifts downstream spans accurately")
    func applyFixUpdatesTextAndShiftsSpans() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.loadWritingOverlaySample()

        coordinator.applySelectedFix() // GRM-0142: "has" -> "have" (+1 byte)
        #expect(coordinator.overlayText.contains("I think we have a solid plan"))
        #expect(coordinator.diagnostics.count == 4)
        #expect(coordinator.grammarDiagnosticCount == 1)
        #expect(coordinator.clarityDiagnosticCount == 3)
        #expect(coordinator.selectedIssueID == "CLR-0310")

        // Next fix should still hit the exact shifted span for "very very tight"
        coordinator.applySelectedFix()
        #expect(coordinator.overlayText.contains("beta window is extremely tight"))
        #expect(coordinator.diagnostics.count == 3)
    }

    @Test("Accept all applies every fix cleanly in reverse offset order")
    func acceptAllFixesRewritesDocument() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.loadWritingOverlaySample()

        coordinator.acceptAllFixes()
        #expect(coordinator.diagnostics.isEmpty)
        #expect(coordinator.selectedIssueID == nil)
        #expect(!coordinator.isPopoverPresented)
        #expect(coordinator.overlayText.contains("we have a solid plan"))
        #expect(coordinator.overlayText.contains("extremely tight"))
        #expect(coordinator.overlayText.contains("decide whether to move the launch"))
        #expect(coordinator.overlayText.contains("Thursday to discuss options"))
        #expect(coordinator.overlayText.contains("works for your calendar"))
    }

    @Test("Ignore removes diagnostic without altering document text")
    func ignoreLeavesTextUnchanged() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.loadWritingOverlaySample()
        let original = coordinator.overlayText

        coordinator.ignoreSelectedIssue()
        #expect(coordinator.overlayText == original)
        #expect(coordinator.diagnostics.count == 4)
        #expect(coordinator.selectedIssueID == "CLR-0310")
    }

    @Test("Escape clears selection first, then closes inspector drawer")
    func escapeBehaviorMatchesSpec() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.loadWritingOverlaySample()

        coordinator.handleOverlayEscape()
        #expect(coordinator.selectedIssueID == nil)
        #expect(!coordinator.isPopoverPresented)
        #expect(coordinator.isInspectorDrawerExpanded)

        coordinator.handleOverlayEscape()
        #expect(!coordinator.isInspectorDrawerExpanded)
    }

    @Test("Inline text segmentation preserves exact paragraph text and attaches diagnostics")
    func inlineSegmentationPreservesExactText() {
        let sample = "I think we has a solid plan and very very tight timing."
        let diagnostics = WritingOverlaySample.makeDiagnostics(in: sample)
        let segments = InlineTextSegment.build(
            in: sample,
            paragraphRange: 0..<sample.utf8.count,
            diagnostics: diagnostics
        )

        let reconstructed = segments.map(\.text).joined()
        #expect(reconstructed == sample)
        #expect(segments.compactMap { $0.diagnostic?.ruleID } == ["GRM-0142", "CLR-0310"])
    }

    @Test("Writing Overlay 2.1 views instantiate cleanly")
    func overlayViewsInstantiate() {
        let coordinator = AppCoordinator.makeStub()
        coordinator.loadWritingOverlaySample()

        _ = WritingOverlayView(coordinator: coordinator)
        _ = IssueInspectorDrawerView(coordinator: coordinator)
        _ = MenuBarLocalChipView()
        if let diag = coordinator.selectedDiagnostic {
            _ = InspectorPopoverView(
                diagnostic: diag,
                latencyMs: coordinator.lastLintLatencyMs,
                onAccept: {},
                onDismiss: {}
            )
        }
    }
}
