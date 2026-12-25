package dev.wordsmith.android

import android.accessibilityservice.AccessibilityService
import android.view.accessibility.AccessibilityEvent

/**
 * Optional on-device Accessibility helper that strictly skips password inputs
 * and hard-blocked password manager packages before reading any node text.
 */
class WordsmithAccessibilityService : AccessibilityService() {
    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        val ev = event ?: return
        val pkg = ev.packageName?.toString()
        val isPassword = ev.isPassword || (ev.source?.isPassword == true)
        if (PrivacyGuard.shouldSkipNode(pkg, isPassword)) {
            return
        }
        val text = ev.source?.text?.toString() ?: return
        if (text.isBlank() || text.length > 20_000) return
        // Runs deterministically on-device; zero network access is granted to this app.
        val _issues = WordsmithEngine.lint(text)
    }

    override fun onInterrupt() {}
}
