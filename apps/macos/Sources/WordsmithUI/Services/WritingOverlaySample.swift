import Foundation

/// Sample document and diagnostics mirroring `uxpilot/uxpilot_code.html` (Section 2.1).
public enum WritingOverlaySample {
    public static let documentTitle = "Re: Q3 launch timeline"
    public static let recipientLine = "To: Dana Whitfield"
    public static let hostAppName = "Notes"
    public static let sampleLatencyMs: UInt64 = 3

    public static let bodyText = """
    Hi Dana,

    Thanks for sending over the roadmap. I think we has a solid plan, but I wanted to flag that the beta window is very very tight and we should probably make a decision on whether or not to move the launch.

    Could we get on a call Thursday to discuss about options? Let me know what works for you're calendar.

    Best,
    Sam
    """

    public static func makeDiagnostics(in text: String = bodyText) -> [DiagnosticSchema] {
        struct Seed {
            let ruleID: String
            let ruleName: String
            let category: CategorySchema
            let severity: SeveritySchema
            let target: String
            let replacement: String
            let message: String
        }

        let seeds: [Seed] = [
            Seed(
                ruleID: "GRM-0142",
                ruleName: "subject-verb-we-has",
                category: .grammar,
                severity: .error,
                target: "has",
                replacement: "have",
                message: "Subject–verb agreement: “we” takes “have”."
            ),
            Seed(
                ruleID: "CLR-0310",
                ruleName: "repeated-intensifier",
                category: .clarity,
                severity: .warning,
                target: "very very tight",
                replacement: "extremely tight",
                message: "Intensifier repeated. One stronger word reads cleaner."
            ),
            Seed(
                ruleID: "CLR-0087",
                ruleName: "wordy-decision-phrase",
                category: .clarity,
                severity: .warning,
                target: "make a decision on whether or not to",
                replacement: "decide whether to",
                message: "Wordy phrase. A verb says it faster."
            ),
            Seed(
                ruleID: "CLR-0219",
                ruleName: "redundant-preposition-discuss",
                category: .clarity,
                severity: .warning,
                target: "discuss about",
                replacement: "discuss",
                message: "“Discuss” is transitive; drop “about”."
            ),
            Seed(
                ruleID: "GRM-0508",
                ruleName: "possessive-your",
                category: .grammar,
                severity: .error,
                target: "for you're calendar",
                replacement: "for your calendar",
                message: "Possessive needed: “your”, not “you're”."
            )
        ]

        return seeds.compactMap { seed in
            guard let range = text.range(of: seed.target) else { return nil }
            let span = makeSpan(for: range, in: text)
            return DiagnosticSchema(
                ruleID: seed.ruleID,
                ruleName: seed.ruleName,
                packID: "general",
                category: seed.category,
                severity: seed.severity,
                span: span,
                matchedText: seed.target,
                message: seed.message,
                replacement: seed.replacement,
                suggestions: ["Replace with '\(seed.replacement)'"],
                slmPrompt: nil
            )
        }
    }

    public static func makeSpan(for range: Range<String.Index>, in text: String) -> SpanSchema {
        let byteStart = text.utf8.distance(from: text.utf8.startIndex, to: range.lowerBound)
        let byteEnd = text.utf8.distance(from: text.utf8.startIndex, to: range.upperBound)
        let utf16Start = text.utf16.distance(from: text.utf16.startIndex, to: range.lowerBound)
        let utf16End = text.utf16.distance(from: text.utf16.startIndex, to: range.upperBound)

        let prefix = text[..<range.lowerBound]
        let lines = prefix.split(separator: "\n", omittingEmptySubsequences: false)
        let line = lines.count
        let column = (lines.last?.count ?? 0) + 1

        return SpanSchema(
            byteStart: byteStart,
            byteEnd: byteEnd,
            utf16Start: utf16Start,
            utf16End: utf16End,
            line: line,
            column: column
        )
    }
}
