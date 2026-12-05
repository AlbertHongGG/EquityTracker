package com.jasonhong.equity_tracker.paymentcapture

class RuleEvaluator {

    fun evaluate(event: RawNotificationEvent, rules: List<CaptureRule>): CaptureRule? {
        val fullText = "${event.title} ${event.body}".trim()
        if (fullText.isEmpty()) return null

        for (rule in rules) {
            if (!rule.isEnabled) continue
            if (!matchesSource(event, rule)) continue
            if (containsAny(fullText, rule.excludeKeywords)) continue
            if (rule.bodyKeywords.isNotEmpty() && !containsAny(fullText, rule.bodyKeywords)) continue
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
        return keywords.any { kw -> kw.isNotEmpty() && text.contains(kw, ignoreCase = true) }
    }
}
