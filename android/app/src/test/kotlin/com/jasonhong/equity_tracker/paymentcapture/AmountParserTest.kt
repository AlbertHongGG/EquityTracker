package com.jasonhong.equity_tracker.paymentcapture

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.math.BigDecimal

class AmountParserTest {

    private val parser = AmountParser()

    @Test
    fun `parses TWD amount with comma`() {
        val res = parser.parse("卡號末四碼1234於12:30消費NT$1,280元")
        assertEquals("TWD", res?.currencyCode)
        assertEquals(BigDecimal("1280"), res?.amountMajor)
    }

    @Test
    fun `parses JPY suffix and prefix`() {
        val res1 = parser.parse("刷卡消費 3,500 日圓")
        assertEquals("JPY", res1?.currencyCode)
        assertEquals(BigDecimal("3500"), res1?.amountMajor)

        val res2 = parser.parse("授權消費 ¥980")
        assertEquals("JPY", res2?.currencyCode)
        assertEquals(BigDecimal("980"), res2?.amountMajor)
    }

    @Test
    fun `parses USD decimal amount`() {
        val res = parser.parse("Online payment USD 19.99 completed")
        assertEquals("USD", res?.currencyCode)
        assertEquals(BigDecimal("19.99"), res?.amountMajor)
    }

    @Test
    fun `strips card last four digits and time before fallback parsing`() {
        val res = parser.parse("卡號末四碼 8899 於 14:25 消費 450 元")
        assertNull(res?.currencyCode)
        assertEquals(BigDecimal("450"), res?.amountMajor)
    }

    @Test
    fun `rejects zero or unreasonably large numbers`() {
        assertNull(parser.parse("消費 NT$0"))
        assertNull(parser.parse("消費 NT$10000000"))
    }
}
