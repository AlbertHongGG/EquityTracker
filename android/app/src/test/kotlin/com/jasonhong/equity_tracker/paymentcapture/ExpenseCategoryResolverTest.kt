package com.jasonhong.equity_tracker.paymentcapture

import org.junit.Assert.assertEquals
import org.junit.Test

class ExpenseCategoryResolverTest {

    private data class FakeCategory(
        val id: String,
        val name: String,
        val isEnabled: Boolean = true
    )

    private class FakeCategoryLookup(
        private val categories: List<FakeCategory>
    ) : CategoryLookup {
        override fun findEnabledExpenseById(id: String): Pair<String, String>? =
            categories.firstOrNull { it.id == id && it.isEnabled }?.let { it.id to it.name }

        override fun findEnabledExpenseByName(name: String): Pair<String, String>? =
            categories.firstOrNull { it.name == name && it.isEnabled }?.let { it.id to it.name }

        override fun findFirstEnabledExpense(): Pair<String, String>? =
            categories.firstOrNull { it.isEnabled }?.let { it.id to it.name }

        override fun findAnyExpense(): Pair<String, String>? =
            categories.firstOrNull()?.let { it.id to it.name }
    }

    private val resolver = ExpenseCategoryResolver()

    @Test
    fun `prefers ruleCategoryId over defaultCategoryId and system defaults`() {
        val lookup = FakeCategoryLookup(
            listOf(
                FakeCategory("food", "伙食"),
                FakeCategory("cc", "信用卡"),
                FakeCategory("dining", "餐飲")
            )
        )
        val result = resolver.resolve(lookup, ruleCategoryId = "dining", defaultCategoryId = "cc")
        assertEquals("dining" to "餐飲", result)
    }

    @Test
    fun `falls back to 信用卡 instead of first expense category when IDs are null`() {
        val lookup = FakeCategoryLookup(
            listOf(
                FakeCategory("food", "伙食"),
                FakeCategory("cc", "信用卡"),
                FakeCategory("other", "其他")
            )
        )
        val result = resolver.resolve(lookup, ruleCategoryId = null, defaultCategoryId = null)
        assertEquals("cc" to "信用卡", result)
    }

    @Test
    fun `skips disabled category ID and falls back to 其他 when 信用卡 is disabled`() {
        val lookup = FakeCategoryLookup(
            listOf(
                FakeCategory("food", "伙食"),
                FakeCategory("cc", "信用卡", isEnabled = false),
                FakeCategory("other", "其他")
            )
        )
        val result = resolver.resolve(lookup, ruleCategoryId = "cc", defaultCategoryId = "missing")
        assertEquals("other" to "其他", result)
    }
}
