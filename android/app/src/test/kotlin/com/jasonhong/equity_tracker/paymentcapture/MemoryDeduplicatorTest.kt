package com.jasonhong.equity_tracker.paymentcapture

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MemoryDeduplicatorTest {

    @Test
    fun `blocks duplicate raw key within window and allows after expiry`() {
        var now = 1_000L
        val dedup = MemoryDeduplicator(rawKeyWindowMs = 10_000L, clock = { now })

        assertTrue(dedup.shouldProcessRaw("notif_1"))
        now += 5_000L
        assertFalse(dedup.shouldProcessRaw("notif_1"))
        now += 6_000L
        assertTrue(dedup.shouldProcessRaw("notif_1"))
    }

    @Test
    fun `blocks identical semantic expense within window`() {
        var now = 1_000L
        val dedup = MemoryDeduplicator(semanticWindowMs = 15_000L, clock = { now })

        assertTrue(dedup.shouldProcessExpense("esun", "TWD", 150L))
        now += 3_000L
        assertFalse(dedup.shouldProcessExpense("esun", "TWD", 150L))
        assertTrue(dedup.shouldProcessExpense("esun", "TWD", 200L))
    }
}
