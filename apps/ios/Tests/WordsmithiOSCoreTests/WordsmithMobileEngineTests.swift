import Testing
@testable import WordsmithiOSCore

@Suite("Wordsmith iOS Core")
struct WordsmithMobileEngineTests {
    @Test("Zero network access and password fields always skipped")
    func privacyGuard() {
        #expect(!MobilePrivacyGuard.allowsNetworkAccess)
        #expect(MobilePrivacyGuard.shouldSkipField(isSecureTextEntry: true))
        #expect(!MobilePrivacyGuard.shouldSkipField(isSecureTextEntry: false))
    }

    @Test("Preserves leading case, fixes issues, and honors custom dictionary")
    func lintAndFix() {
        let issues = WordsmithMobileEngine.lint(text: "We has teh calender ready.")
        #expect(issues.contains(where: { $0.ruleID == "GRM-0142" && $0.replacement == "We have" }))
        let fixed = WordsmithMobileEngine.applyAllFixes(to: "We has teh calender ready.", issues: issues)
        #expect(fixed == "We have the calendar ready.")
        #expect(WordsmithMobileEngine.lint(text: "teh", dictionary: ["teh"]).isEmpty)
    }

    @Test("Decodes native wtw_lint_auto_language JSON envelope")
    func nativeEnvelopeDecoding() {
        let json = """
        {"ok":true,"data":{"language":"en","result":{"diagnostics":[{"rule_id":"GRM-0142","category":"grammar","matched_text":"We has","replacement":"we have","message":"Use have."}]}}}
        """
        let issues = WordsmithMobileEngine.parseNativeLintJSON(json)
        #expect(issues.count == 1)
        #expect(issues[0].matched == "We has")
        #expect(issues[0].replacement == "We have")
    }
}
