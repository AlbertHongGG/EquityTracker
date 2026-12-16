package com.jasonhong.equity_tracker.paymentcapture

data class EffectiveKeywordSet(
    val bodyKeywords: List<String>,
    val excludeKeywords: List<String>
)

class RuleEvaluator {

    /**
     * 解析單一規則與全域策略合併後的有效關鍵字集合（Local 優先級高於 Global）：
     * - effectiveExcludes = local.excludeKeywords ∪ (global.excludeKeywords \ local.bodyKeywords)
     * - effectiveBodies   = local.bodyKeywords    ∪ (global.bodyKeywords    \ local.excludeKeywords)
     */
    fun resolveEffectiveKeywords(
        rule: CaptureRule,
        globalKeywords: GlobalKeywordPolicy
    ): EffectiveKeywordSet {
        val localBodyNorm = rule.bodyKeywords
            .map { it.trim().lowercase() }
            .filter { it.isNotEmpty() }
            .toSet()

        val localExcludeNorm = rule.excludeKeywords
            .map { it.trim().lowercase() }
            .filter { it.isNotEmpty() }
            .toSet()

        val effectiveGlobalExcludes = globalKeywords.excludeKeywords.filter { kw ->
            val norm = kw.trim().lowercase()
            norm.isNotEmpty() && norm !in localBodyNorm
        }

        val effectiveGlobalBodies = globalKeywords.bodyKeywords.filter { kw ->
            val norm = kw.trim().lowercase()
            norm.isNotEmpty() && norm !in localExcludeNorm
        }

        return EffectiveKeywordSet(
            bodyKeywords = rule.bodyKeywords + effectiveGlobalBodies,
            excludeKeywords = rule.excludeKeywords + effectiveGlobalExcludes
        )
    }

    fun evaluate(
        event: RawNotificationEvent,
        rules: List<CaptureRule>,
        globalKeywords: GlobalKeywordPolicy = GlobalKeywordPolicy()
    ): CaptureRule? {
        val fullText = "${event.title} ${event.body}".trim()
        if (fullText.isEmpty()) return null

        for (rule in rules) {
            if (!rule.isEnabled) continue
            if (!matchesSource(event, rule)) continue
            val effective = resolveEffectiveKeywords(rule, globalKeywords)
            if (containsAny(fullText, effective.excludeKeywords)) continue
            if (effective.bodyKeywords.isNotEmpty() && !containsAny(fullText, effective.bodyKeywords)) continue
            return rule
        }
        return null
    }

    private fun matchesSource(event: RawNotificationEvent, rule: CaptureRule): Boolean {
        val packageMatched = rule.packageNames.isNotEmpty() &&
            event.packageName.isNotEmpty() &&
            rule.packageNames.any { pkg -> event.packageName.contains(pkg, ignoreCase = true) }

        val titleMatched = rule.titleKeywords.isNotEmpty() &&
            event.title.isNotEmpty() &&
            rule.titleKeywords.any { kw -> event.title.contains(kw, ignoreCase = true) }

        return when (rule.matchPolicy) {
            MatchPolicy.PACKAGE_OR_TITLE -> packageMatched || titleMatched
            MatchPolicy.PACKAGE_AND_TITLE -> packageMatched && titleMatched
        }
    }

    private fun containsAny(text: String, keywords: List<String>): Boolean {
        return keywords.any { kw ->
            val trimmed = kw.trim()
            trimmed.isNotEmpty() && text.contains(trimmed, ignoreCase = true)
        }
    }
}
