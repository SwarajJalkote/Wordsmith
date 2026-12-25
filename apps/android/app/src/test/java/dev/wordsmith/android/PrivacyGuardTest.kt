package dev.wordsmith.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PrivacyGuardTest {
    @Test
    fun blocksPasswordManagersAndPasswordFields() {
        assertEquals(PrivacyGuard.Mode.HARD_BLOCKED, PrivacyGuard.classifyPackage("com.agilebits.onepassword"))
        assertEquals(PrivacyGuard.Mode.HARD_BLOCKED, PrivacyGuard.classifyPackage("com.x8bit.bitwarden"))
        assertTrue(PrivacyGuard.shouldSkipNode("com.google.android.gm", isPassword = true))
        assertTrue(PrivacyGuard.shouldSkipNode("com.termux", isPassword = false))
        assertFalse(PrivacyGuard.shouldSkipNode("com.google.android.gm", isPassword = false))
    }

    @Test
    fun fallbackLinterFixesCommonIssuesAndRespectsDictionary() {
        val issues = WordsmithEngine.lint("We has teh calender ready.")
        assertTrue(issues.any { it.ruleId == "GRM-0142" })
        val fixed = WordsmithEngine.applyAllFixes("We has teh calender ready.", issues)
        assertEquals("We have the calendar ready.", fixed)

        val protected = WordsmithEngine.lint("teh", dictionary = setOf("teh"))
        assertTrue(protected.isEmpty())
    }
}
