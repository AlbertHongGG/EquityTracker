package com.jasonhong.equity_tracker.autobookkeeping

import com.jasonhong.equity_tracker.currency.CurrencySpec
import java.math.BigDecimal

class NotificationRuleMatcher {

    private data class CurrencyAmountMatch(
        val currencyCode: String?,
        val amountMajor: BigDecimal
    )

    private val currencyTokenPatterns: List<Pair<Regex, String>> = listOf(
        Regex("""(?:JPY|日幣|日圓|円|¥)\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?""", RegexOption.IGNORE_CASE) to "JPY",
        Regex("""([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)\s*(?:日幣|日圓|円|JPY)""", RegexOption.IGNORE_CASE) to "JPY",
        Regex("""(?:USD|US\$|美元|美金)\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?""", RegexOption.IGNORE_CASE) to "USD",
        Regex("""(?:EUR|€|歐元)\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?""", RegexOption.IGNORE_CASE) to "EUR",
        Regex("""(?:KRW|₩|韓元|韓幣)\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)""", RegexOption.IGNORE_CASE) to "KRW",
        Regex("""(?:GBP|£|英鎊)\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?""", RegexOption.IGNORE_CASE) to "GBP",
        Regex("""(?:HKD|HK\$|港幣)\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?""", RegexOption.IGNORE_CASE) to "HKD",
        Regex("""(?:NT\$|TWD|新台幣|台幣)\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?""", RegexOption.IGNORE_CASE) to "TWD"
    )

    private val fallbackAmountRegexes = listOf(
        Regex(
            """(?:消費|刷卡|付款|支付|金額|授權|交易|扣款|\$)\D{0,8}?([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?(?:\s*元)?""",
            RegexOption.IGNORE_CASE
        ),
        Regex(
            """(?<![0-9])([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?\s*元"""
        )
    )

    private val interferenceCardRegex = Regex("""(?:末四碼|末4碼|卡號末|卡號)\s*\d+""")
    private val interferenceTimeRegex = Regex("""\d{1,2}:\d{2}""")

    fun matchAndParse(
        event: RawNotificationEvent,
        rules: List<NotificationRuleDto>,
        systemPrimaryCurrency: String = CurrencySpec.DEFAULT_PRIMARY_CODE
    ): MatchedExpense? {
        val fullText = "${event.title} ${event.body}".trim()
        if (fullText.isEmpty()) return null

        for (rule in rules) {
            if (!rule.isEnabled) continue

            val packageMatched = rule.packageNames.isNotEmpty() && rule.packageNames.any { pkg ->
                event.packageName.isNotEmpty() && event.packageName.contains(pkg, ignoreCase = true)
            }

            val titleMatched = rule.titleKeywords.isNotEmpty() && rule.titleKeywords.any { kw ->
                event.title.contains(kw, ignoreCase = true)
            }

            if (event.packageName == "jp.naver.line.android") {
                val isLinePayTitle = rule.titleKeywords.any { kw ->
                    event.title.contains(kw, ignoreCase = true)
                }
                if (!isLinePayTitle) {
                    continue
                }
            }

            if (!packageMatched && !titleMatched) continue

            val hasNegative = rule.negativeKeywords.any { neg ->
                fullText.contains(neg, ignoreCase = true)
            }
            if (hasNegative) continue

            if (rule.bodyKeywords.isNotEmpty()) {
                val hasBodyKw = rule.bodyKeywords.any { kw ->
                    fullText.contains(kw, ignoreCase = true)
                }
                if (!hasBodyKw) continue
            }

            val extracted = extractCurrencyAndAmount(fullText) ?: continue
            val resolvedCurrency = CurrencySpec.resolveOrDefault(
                extracted.currencyCode ?: rule.defaultCurrencyCode,
                fallbackCode = systemPrimaryCurrency
            ).code
            val amountMinor = CurrencySpec.majorToMinorUnits(extracted.amountMajor, resolvedCurrency)
            if (amountMinor <= 0L) continue

            return MatchedExpense(
                ruleId = rule.id,
                ruleName = rule.name,
                transactionTitle = rule.defaultTransactionTitle,
                currencyCode = resolvedCurrency,
                amountMinor = amountMinor,
                categoryId = rule.defaultCategoryId,
                timestamp = event.timestamp,
                rawBody = if (event.body.isNotEmpty()) event.body else event.title
            )
        }

        return null
    }

    private fun extractCurrencyAndAmount(text: String): CurrencyAmountMatch? {
        val sanitized = text.replace(interferenceCardRegex, "")
            .replace(interferenceTimeRegex, "")

        for ((regex, code) in currencyTokenPatterns) {
            val match = regex.find(sanitized)
            if (match != null) {
                val dec = buildBigDecimal(match)
                if (dec != null && dec > BigDecimal.ZERO && dec < BigDecimal("10000000")) {
                    return CurrencyAmountMatch(currencyCode = code, amountMajor = dec)
                }
            }
        }

        for (regex in fallbackAmountRegexes) {
            val match = regex.find(sanitized)
            if (match != null) {
                val dec = buildBigDecimal(match)
                if (dec != null && dec > BigDecimal.ZERO && dec < BigDecimal("10000000")) {
                    return CurrencyAmountMatch(currencyCode = null, amountMajor = dec)
                }
            }
        }

        return null
    }

    private fun buildBigDecimal(match: MatchResult): BigDecimal? {
        val intPart = match.groups[1]?.value?.replace(",", "") ?: return null
        val fracPart = if (match.groups.size > 2) match.groups[2]?.value else null
        val raw = if (!fracPart.isNullOrEmpty()) "$intPart.$fracPart" else intPart
        return raw.toBigDecimalOrNull()
    }
}
