package com.jasonhong.equity_tracker.paymentcapture

import java.math.BigDecimal

class AmountParser {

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
    private val maxAmountExclusive = BigDecimal("10000000")

    fun parse(text: String): ParsedAmount? {
        if (text.isBlank()) return null

        val sanitized = text
            .replace(interferenceCardRegex, "")
            .replace(interferenceTimeRegex, "")

        for ((regex, code) in currencyTokenPatterns) {
            val match = regex.find(sanitized) ?: continue
            val dec = buildValidDecimal(match)
            if (dec != null) {
                return ParsedAmount(currencyCode = code, amountMajor = dec)
            }
        }

        for (regex in fallbackAmountRegexes) {
            val match = regex.find(sanitized) ?: continue
            val dec = buildValidDecimal(match)
            if (dec != null) {
                return ParsedAmount(currencyCode = null, amountMajor = dec)
            }
        }

        return null
    }

    private fun buildValidDecimal(match: MatchResult): BigDecimal? {
        val intPart = match.groups[1]?.value?.replace(",", "") ?: return null
        val fracPart = if (match.groups.size > 2) match.groups[2]?.value else null
        val raw = if (!fracPart.isNullOrEmpty()) "$intPart.$fracPart" else intPart
        val dec = raw.toBigDecimalOrNull() ?: return null
        return if (dec > BigDecimal.ZERO && dec < maxAmountExclusive) dec else null
    }
}
