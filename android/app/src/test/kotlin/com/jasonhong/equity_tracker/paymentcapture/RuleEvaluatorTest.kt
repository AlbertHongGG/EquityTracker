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
}
