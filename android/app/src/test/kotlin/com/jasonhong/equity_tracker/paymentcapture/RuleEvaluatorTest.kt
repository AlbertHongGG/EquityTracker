package com.jasonhong.equity_tracker.paymentcapture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class RuleEvaluatorTest {

    private val evaluator = RuleEvaluator()

    private fun bankRule(
        id: String = "esun",
        isEnabled: Boolean = true,
        matchPolicy: MatchPolicy = MatchPolicy.PACKAGE_OR_TITLE
    ) = CaptureRule(
        id = id,
        name = "玉山銀行",
        matchPolicy = matchPolicy,
        packageNames = listOf("com.esunbank"),
        titleKeywords = listOf("玉山"),
        bodyKeywords = listOf("消費", "刷卡"),
        excludeKeywords = listOf("驗證碼", "帳單", "取消"),
        transactionTitle = "玉山銀行刷卡",
        categoryId = null,
        isEnabled = isEnabled
    )

    private fun linePayRule() = CaptureRule(
        id = "linepay",
        name = "LINE Pay",
        matchPolicy = MatchPolicy.PACKAGE_AND_TITLE,
        packageNames = listOf("jp.naver.line.android"),
        titleKeywords = listOf("LINE Pay", "LINE 錢包"),
        bodyKeywords = listOf("付款", "消費"),
        excludeKeywords = listOf("驗證碼", "取消"),
        transactionTitle = "LINE Pay 消費",
        categoryId = null,
        isEnabled = true
    )

    @Test
    fun `matches bank rule by package name even without title keyword`() {
        val event = RawNotificationEvent(
            key = "k1",
            packageName = "com.esunbank.ESUNWALLET",
            title = "交易通知",
            body = "您於星巴克消費 NT$150",
            timestamp = 1000L
        )
        val matched = evaluator.evaluate(event, listOf(bankRule()))
        assertEquals("esun", matched?.id)
    }

    @Test
    fun `packageAndTitle blocks regular LINE chat messages containing payment keywords`() {
        val chatEvent = RawNotificationEvent(
            key = "k2",
            packageName = "jp.naver.line.android",
            title = "王小明",
            body = "我剛剛用手機付款 500 元給你囉",
            timestamp = 1000L
        )
        assertNull(evaluator.evaluate(chatEvent, listOf(linePayRule())))
    }

    @Test
    fun `packageAndTitle matches genuine LINE Wallet payment notification`() {
        val walletEvent = RawNotificationEvent(
            key = "k3",
            packageName = "jp.naver.line.android",
            title = "LINE 錢包",
            body = "付款完成 NT$320",
            timestamp = 1000L
        )
        val matched = evaluator.evaluate(walletEvent, listOf(linePayRule()))
        assertEquals("linepay", matched?.id)
    }

    @Test
    fun `excludeKeywords rejects OTP or bill alerts`() {
        val otpEvent = RawNotificationEvent(
            key = "k4",
            packageName = "com.esunbank",
            title = "玉山銀行",
            body = "刷卡消費驗證碼 123456",
            timestamp = 1000L
        )
        assertNull(evaluator.evaluate(otpEvent, listOf(bankRule())))
    }

    @Test
    fun `disabled rule is skipped`() {
        val event = RawNotificationEvent(
            key = "k5",
            packageName = "com.esunbank",
            title = "玉山銀行",
            body = "刷卡消費 200 元",
            timestamp = 1000L
        )
        assertNull(evaluator.evaluate(event, listOf(bankRule(isEnabled = false))))
    }

    @Test
    fun `local body keyword overrides global exclude keyword`() {
        val global = GlobalKeywordPolicy(
            bodyKeywords = listOf("消費", "刷卡"),
            excludeKeywords = listOf("元", "驗證碼")
        )
        val esunWithOverride = bankRule().copy(
            bodyKeywords = listOf("元"),
            excludeKeywords = emptyList()
        )
        val event = RawNotificationEvent(
            key = "k6",
            packageName = "com.esunbank",
            title = "玉山銀行",
            body = "玉山刷卡 280 元",
            timestamp = 1000L
        )

        val matched = evaluator.evaluate(event, listOf(esunWithOverride), global)
        assertEquals("esun", matched?.id)
    }

    @Test
    fun `overriding one global exclude keyword still respects other global exclude keywords`() {
        val global = GlobalKeywordPolicy(
            bodyKeywords = listOf("消費", "刷卡"),
            excludeKeywords = listOf("元", "驗證碼")
        )
        val esunWithOverride = bankRule().copy(
            bodyKeywords = listOf("元"),
            excludeKeywords = emptyList()
        )
        val otpEvent = RawNotificationEvent(
            key = "k7",
            packageName = "com.esunbank",
            title = "玉山銀行",
            body = "玉山驗證碼 123456（交易 0 元）",
            timestamp = 1000L
        )

        assertNull(evaluator.evaluate(otpEvent, listOf(esunWithOverride), global))
    }

    @Test
    fun `local exclude keyword overrides global body keyword case-insensitively`() {
        val global = GlobalKeywordPolicy(
            bodyKeywords = listOf("TWD", "消費"),
            excludeKeywords = listOf("驗證碼")
        )
        val ruleWithLocalExclude = bankRule().copy(
            bodyKeywords = emptyList(),
            excludeKeywords = listOf("twd")
        )
        val event = RawNotificationEvent(
            key = "k8",
            packageName = "com.esunbank",
            title = "玉山銀行",
            body = "帳務通知 TWD 500",
            timestamp = 1000L
        )

        assertNull(evaluator.evaluate(event, listOf(ruleWithLocalExclude), global))
    }

    @Test
    fun `rule with empty local keywords inherits global body and exclude keywords`() {
        val global = GlobalKeywordPolicy(
            bodyKeywords = listOf("刷卡", "消費"),
            excludeKeywords = listOf("退款")
        )
        val leanRule = bankRule().copy(
            bodyKeywords = emptyList(),
            excludeKeywords = emptyList()
        )

        val expenseEvent = RawNotificationEvent(
            key = "k9",
            packageName = "com.esunbank",
            title = "玉山銀行",
            body = "刷卡 350",
            timestamp = 1000L
        )
        val refundEvent = RawNotificationEvent(
            key = "k10",
            packageName = "com.esunbank",
            title = "玉山銀行",
            body = "刷卡退款 350",
            timestamp = 1000L
        )

        assertEquals("esun", evaluator.evaluate(expenseEvent, listOf(leanRule), global)?.id)
        assertNull(evaluator.evaluate(refundEvent, listOf(leanRule), global))
    }
}
