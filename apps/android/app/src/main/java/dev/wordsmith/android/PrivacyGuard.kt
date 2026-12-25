package dev.wordsmith.android

/**
 * Local-only privacy guard mirroring desktop Wordsmith rules.
 * Always refuses password inputs and password managers before any text is read.
 */
object PrivacyGuard {
    val hardBlockedPackages: Set<String> = setOf(
        "com.agilebits.onepassword",
        "com.onepassword.android",
        "com.x8bit.bitwarden",
        "keepass2android.keepass2android",
        "keepass2android.keepass2android_nonet",
        "com.lastpass.lpandroid",
        "com.dashlane",
        "org.mozilla.focus",
        "com.google.android.gms.credential",
    )

    val shieldedPackages: Set<String> = setOf(
        "com.termux",
        "jackpal.androidterm",
        "com.server.auditor.ssh.client",
    )

    enum class Mode { ACTIVE, SHIELDED_PAUSED, HARD_BLOCKED }

    fun classifyPackage(packageName: String?, enabledShielded: Set<String> = emptySet()): Mode {
        val pkg = packageName?.trim()?.lowercase().orEmpty()
        if (pkg.isEmpty()) return Mode.ACTIVE
        if (pkg in hardBlockedPackages) return Mode.HARD_BLOCKED
        if (pkg in shieldedPackages && pkg !in enabledShielded) return Mode.SHIELDED_PAUSED
        return Mode.ACTIVE
    }

    fun shouldSkipNode(packageName: String?, isPassword: Boolean, enabledShielded: Set<String> = emptySet()): Boolean {
        if (isPassword) return true
        return classifyPackage(packageName, enabledShielded) != Mode.ACTIVE
    }
}
