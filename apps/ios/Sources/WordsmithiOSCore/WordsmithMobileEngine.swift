import Foundation

public struct MobileWritingIssue: Equatable, Sendable, Identifiable {
    public let id: String
    public let ruleID: String
    public let category: String
    public let matched: String
    public let replacement: String
    public let message: String

    public init(ruleID: String, category: String, matched: String, replacement: String, message: String) {
        self.id = "\(ruleID):\(matched)"
        self.ruleID = ruleID
        self.category = category
        self.matched = matched
        self.replacement = replacement
        self.message = message
    }
}

/// On-device privacy guard shared by the iOS/iPadOS app and keyboard extension.
public enum MobilePrivacyGuard {
    /// Keyboard extension declares `RequestsOpenAccess = false`, so iOS itself blocks all network access.
    public static let allowsNetworkAccess = false

    public static func shouldSkipField(isSecureTextEntry: Bool) -> Bool {
        isSecureTextEntry
    }
}

/// Shared on-device writing checker for iOS & iPadOS (`0 bytes sent externally`).
/// Decodes `wtw_lint_auto_language` JSON envelopes when linked against `WtwFFI.xcframework`,
/// with a compact deterministic fallback linter for standalone previews & tests.
public enum WordsmithMobileEngine {
    public static let supportedLanguages = ["auto", "en", "es", "zh", "hi", "fr"]

    private struct FallbackRule {
        let pattern: String
        let ruleID: String
        let category: String
        let replacement: String
        let message: String
    }

    private static let fallbackRules: [FallbackRule] = [
        .init(pattern: #"\bwe has\b"#, ruleID: "GRM-0142", category: "grammar", replacement: "we have", message: "Subject-verb agreement: 'we' takes 'have'."),
        .init(pattern: #"\btheir is\b"#, ruleID: "GRM-0103", category: "grammar", replacement: "there is", message: "Use 'there is' here."),
        .init(pattern: #"\byou're calendar\b"#, ruleID: "GRM-0508", category: "grammar", replacement: "your calendar", message: "Use possessive 'your' before a noun."),
        .init(pattern: #"\bvery very\b"#, ruleID: "CLR-0310", category: "clarity", replacement: "extremely", message: "Avoid repeating 'very' — pick a stronger word."),
        .init(pattern: #"\bdiscuss about\b"#, ruleID: "CLR-0219", category: "clarity", replacement: "discuss", message: "'Discuss' does not need 'about'."),
        .init(pattern: #"\bteh\b"#, ruleID: "GRM-0102", category: "grammar", replacement: "the", message: "Common typo: 'teh' -> 'the'."),
        .init(pattern: #"\brecieve\b"#, ruleID: "GRM-0102", category: "grammar", replacement: "receive", message: "Spelling: 'recieve' -> 'receive'."),
        .init(pattern: #"\bcalender\b"#, ruleID: "GRM-0102", category: "grammar", replacement: "calendar", message: "Spelling: 'calender' -> 'calendar'."),
    ]

    public static func lint(text: String, dictionary: Set<String> = []) -> [MobileWritingIssue] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let protected = Set(dictionary.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        return fallbackRules.compactMap { rule in
            guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: [.caseInsensitive]),
                  let match = regex.firstMatch(in: text, options: [], range: fullRange) else {
                return nil
            }
            let matched = nsText.substring(with: match.range)
            guard !protected.contains(matched.lowercased()) else { return nil }
            return MobileWritingIssue(
                ruleID: rule.ruleID,
                category: rule.category,
                matched: matched,
                replacement: preserveLeadingCase(original: matched, replacement: rule.replacement),
                message: rule.message
            )
        }
    }

    public static func applyAllFixes(to text: String, issues: [MobileWritingIssue]) -> String {
        var updated = text
        for issue in issues {
            let replacement = preserveLeadingCase(original: issue.matched, replacement: issue.replacement)
            updated = updated.replacingOccurrences(of: issue.matched, with: replacement)
        }
        return updated
    }

    public static func parseNativeLintJSON(_ json: String, dictionary: Set<String> = []) -> [MobileWritingIssue] {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(AutoLintEnvelope.self, from: data),
              envelope.ok,
              let diagnostics = envelope.data?.result.diagnostics else {
            return []
        }
        let protected = Set(dictionary.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return diagnostics.compactMap { d in
            guard !d.matchedText.isEmpty, !protected.contains(d.matchedText.lowercased()) else { return nil }
            let rep = d.replacement ?? d.matchedText
            return MobileWritingIssue(
                ruleID: d.ruleID,
                category: d.category,
                matched: d.matchedText,
                replacement: preserveLeadingCase(original: d.matchedText, replacement: rep),
                message: d.message
            )
        }
    }

    private static func preserveLeadingCase(original: String, replacement: String) -> String {
        guard let firstOrig = original.first, let firstRep = replacement.first else { return replacement }
        if firstOrig.isUppercase && firstRep.isLowercase {
            return String(firstRep).uppercased() + replacement.dropFirst()
        }
        return replacement
    }

    private struct AutoLintEnvelope: Decodable {
        let ok: Bool
        let data: AutoLintData?
    }

    private struct AutoLintData: Decodable {
        let language: String
        let result: AutoLintResult
    }

    private struct AutoLintResult: Decodable {
        let diagnostics: [AutoLintDiag]
    }

    private struct AutoLintDiag: Decodable {
        let ruleID: String
        let category: String
        let matchedText: String
        let replacement: String?
        let message: String

        enum CodingKeys: String, CodingKey {
            case ruleID = "rule_id"
            case category
            case matchedText = "matched_text"
            case replacement
            case message
        }
    }
}
