package dev.wordsmith.android

/**
 * Writing suggestion emitted locally on-device (0 bytes sent externally).
 */
data class WritingIssue(
    val ruleId: String,
    val category: String,
    val matched: String,
    val replacement: String,
    val message: String,
)

/**
 * Bridge to the Rust `libwtw_ffi.so` core when compiled via `scripts/build-android-ffi.sh`,
 * with a compact deterministic fallback linter so the UI runs out-of-the-box during dev.
 */
object WordsmithEngine {
    val supportedLanguages = listOf("auto", "en", "es", "zh", "hi", "fr")

    val nativeLoaded: Boolean = try {
        System.loadLibrary("wtw_ffi")
        true
    } catch (_: UnsatisfiedLinkError) {
        false
    }

    private val fallbackRules = listOf(
        Triple(Regex("\\bwe has\\b", RegexOption.IGNORE_CASE), "we have", WritingIssue("GRM-0142", "grammar", "we has", "we have", "Subject-verb agreement: 'we' takes 'have'.")),
        Triple(Regex("\\btheir is\\b", RegexOption.IGNORE_CASE), "there is", WritingIssue("GRM-0103", "grammar", "their is", "there is", "Use 'there is' here.")),
        Triple(Regex("\\byou're calendar\\b", RegexOption.IGNORE_CASE), "your calendar", WritingIssue("GRM-0508", "grammar", "you're calendar", "your calendar", "Use possessive 'your' before a noun.")),
        Triple(Regex("\\bvery very\\b", RegexOption.IGNORE_CASE), "extremely", WritingIssue("CLR-0310", "clarity", "very very", "extremely", "Avoid repeating 'very' — pick a stronger word.")),
        Triple(Regex("\\bdiscuss about\\b", RegexOption.IGNORE_CASE), "discuss", WritingIssue("CLR-0219", "clarity", "discuss about", "discuss", "'Discuss' does not need 'about'.")),
        Triple(Regex("\\bteh\\b", RegexOption.IGNORE_CASE), "the", WritingIssue("GRM-0102", "grammar", "teh", "the", "Common typo: 'teh' -> 'the'.")),
        Triple(Regex("\\brecieve\\b", RegexOption.IGNORE_CASE), "receive", WritingIssue("GRM-0102", "grammar", "recieve", "receive", "Spelling: 'recieve' -> 'receive'.")),
        Triple(Regex("\\bcalender\\b", RegexOption.IGNORE_CASE), "calendar", WritingIssue("GRM-0102", "grammar", "calender", "calendar", "Spelling: 'calender' -> 'calendar'.")),
    )

    fun lint(text: String, dictionary: Set<String> = emptySet()): List<WritingIssue> {
        if (text.isBlank()) return emptyList()
        val protected = dictionary.map { it.trim().lowercase() }.toSet()
        return fallbackRules.mapNotNull { (regex, _, issue) ->
            val match = regex.find(text) ?: return@mapNotNull null
            if (match.value.lowercase() in protected) return@mapNotNull null
            issue.copy(
                matched = match.value,
                replacement = preserveLeadingCase(match.value, issue.replacement),
            )
        }
    }

    fun applyAllFixes(text: String, issues: List<WritingIssue>): String {
        var updated = text
        for (issue in issues) {
            val replacement = preserveLeadingCase(issue.matched, issue.replacement)
            updated = updated.replace(issue.matched, replacement, ignoreCase = false)
        }
        return updated
    }

    private fun preserveLeadingCase(original: String, replacement: String): String {
        if (original.isEmpty() || replacement.isEmpty()) return replacement
        return if (original[0].isUpperCase() && replacement[0].isLowerCase()) {
            replacement[0].uppercaseChar() + replacement.substring(1)
        } else {
            replacement
        }
    }
}
