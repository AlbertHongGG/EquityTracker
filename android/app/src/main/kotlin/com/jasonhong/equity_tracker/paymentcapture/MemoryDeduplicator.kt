package com.jasonhong.equity_tracker.paymentcapture

import java.util.concurrent.ConcurrentHashMap

class MemoryDeduplicator(
    private val rawKeyWindowMs: Long = 10_000L,
    private val semanticWindowMs: Long = 15_000L,
    private val clock: () -> Long = { System.currentTimeMillis() }
) {
    private val keyTimestamps = ConcurrentHashMap<String, Long>()
    private val semanticTimestamps = ConcurrentHashMap<String, Long>()

    fun shouldProcessRaw(key: String): Boolean {
        if (key.isEmpty()) return true
        val now = clock()
        val lastTime = keyTimestamps[key]
        if (lastTime != null && (now - lastTime) < rawKeyWindowMs) {
            return false
        }
        keyTimestamps[key] = now
        cleanupOldEntries(now)
        return true
    }

    fun shouldProcessExpense(
        ruleId: String,
        currencyCode: String,
        amountMinor: Long
    ): Boolean {
        val now = clock()
        val signature = "$ruleId|$currencyCode|$amountMinor"
        val lastTime = semanticTimestamps[signature]
        if (lastTime != null && (now - lastTime) < semanticWindowMs) {
            return false
        }
        semanticTimestamps[signature] = now
        cleanupOldEntries(now)
        return true
    }

    private fun cleanupOldEntries(now: Long) {
        val cutoff = now - 60_000L
        if (keyTimestamps.size > 80) {
            keyTimestamps.entries.removeIf { it.value < cutoff }
        }
        if (semanticTimestamps.size > 80) {
            semanticTimestamps.entries.removeIf { it.value < cutoff }
        }
    }
}
