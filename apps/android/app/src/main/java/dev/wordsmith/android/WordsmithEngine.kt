package dev.wordsmith.android

import org.json.JSONObject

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
 * Bridge to the native Rust `libwtw_ffi.so` core (all 11 packs / 59 rules across 5 languages)
 * via `wtw_jni.c` when built with `scripts/build-android-ffi.sh`.
 * Gracefully falls back to compact deterministic Kotlin rules if native `.so` libraries aren't bundled.
 */
object WordsmithEngine {
    val supportedLanguages = listOf("auto", "en", "es", "zh", "hi", "fr")

    val nativeLoaded: Boolean = try {
        System.loadLibrary("wtw_ffi")
        System.loadLibrary("wtw_jni")
        true
    } catch (_: UnsatisfiedLinkError) {
        false
    }

    private external fun nativeVersion(): String
    private external fun nativeListPacksJson(): String
    private external fun nativeLintAutoJson(text: String, languageOverride: String?): String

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

    fun engineVersion(): String = if (nativeLoaded) nativeVersion() else "kotlin-fallback"

    fun listPacksJson(): String? = if (nativeLoaded) nativeListPacksJson() else null

    fun lint(
        text: String,
        dictionary: Set<String> = emptySet(),
        languageOverride: String? = null,
    ): List<WritingIssue> {
        if (text.isBlank()) return emptyList()
        val protected = dictionary.map { it.trim().lowercase() }.toSet()

        if (nativeLoaded) {
            return parseNativeLintJson(nativeLintAutoJson(text, languageOverride), protected)
        }

        return fallbackRules.mapNotNull { (regex, _, issue) ->
            val match = regex.find(text) ?: return@mapNotNull null
            if (match.value.lowercase() in protected) return@mapNotNull null
            issue.copy(
                matched = match.value,
                replacement = preserveLeadingCase(match.value, issue.replacement),
            )
        }
    }

    internal fun parseNativeLintJson(json: String, protectedLowercase: Set<String>): List<WritingIssue> {
        val root = JSONObject(json)
        if (!root.optBoolean("ok", false)) return emptyList()
        val diags = root.optJSONObject("data")?.optJSONObject("result")?.optJSONArray("diagnostics")
            ?: return emptyList()

        val out = mutableListOf<WritingIssue>()
        for (i in 0 until diags.length()) {
            val d = diags.optJSONObject(i) ?: continue
            val matched = d.optString("matched_text", "")
            if (matched.isEmpty() || matched.lowercase() in protectedLowercase) continue
            val replacement = if (d.isNull("replacement")) matched else d.optString("replacement", matched)
            out += WritingIssue(
                ruleId = d.optString("rule_id", ""),
                category = d.optString("category", "grammar"),
                matched = matched,
                replacement = preserveLeadingCase(matched, replacement),
                message = d.optString("message", ""),
            )
        }
        return out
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
