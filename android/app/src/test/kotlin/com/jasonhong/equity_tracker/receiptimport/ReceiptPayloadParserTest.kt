package com.jasonhong.equity_tracker.receiptimport

import org.junit.Assert.assertEquals
import org.junit.Test
import java.math.BigDecimal
import java.time.LocalDateTime

class ReceiptPayloadParserTest {

    private val parser = ReceiptPayloadParser()

    @Test
    fun `allows zero amount item and rejects negative amount`() {
        assertEquals(
            BigDecimal.ZERO,
            parser.validateItemAmount(BigDecimal.ZERO, "免費贈品")
        )
        assertEquals(
            BigDecimal("49"),
            parser.validateItemAmount(BigDecimal("49"), "霜淇淋")
        )
    }

    @Test(expected = IllegalArgumentException::class)
    fun `throws when item amount is negative`() {
        parser.validateItemAmount(BigDecimal("-98"), "木瓜牛奶霜淇淋")
    }

    @Test
    fun `normalizes date-only and slash formats to ISO-8601 millis`() {
        val fallback = LocalDateTime.of(2026, 12, 5, 10, 0, 0)
        assertEquals("2026-09-13T00:00:00.000", parser.normalizeIsoDate("2026-09-13", fallback))
        assertEquals("2026-09-13T13:48:01.000", parser.normalizeIsoDate("2026/09/13 13:48:01", fallback))
        assertEquals("2026-09-13T13:48:01.000", parser.normalizeIsoDate("2026-09-13T13:48:01", fallback))
        assertEquals("2026-12-05T10:00:00.000", parser.normalizeIsoDate(null, fallback))
    }
}
