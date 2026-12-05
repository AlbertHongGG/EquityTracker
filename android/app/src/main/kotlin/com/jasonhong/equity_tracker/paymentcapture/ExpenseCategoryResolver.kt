package com.jasonhong.equity_tracker.paymentcapture

import android.database.sqlite.SQLiteDatabase

interface CategoryLookup {
    fun findEnabledExpenseById(id: String): Pair<String, String>?
    fun findEnabledExpenseByName(name: String): Pair<String, String>?
    fun findFirstEnabledExpense(): Pair<String, String>?
    fun findAnyExpense(): Pair<String, String>?
}

class SqliteCategoryLookup(private val db: SQLiteDatabase) : CategoryLookup {

    override fun findEnabledExpenseById(id: String): Pair<String, String>? {
        db.rawQuery(
            "SELECT id, name FROM categories WHERE id = ? AND type = 'expense' AND isEnabled = 1 LIMIT 1",
            arrayOf(id)
        ).use { cursor ->
            if (cursor.moveToFirst()) {
                return Pair(cursor.getString(0), cursor.getString(1) ?: "Expense")
            }
        }
        return null
    }

    override fun findEnabledExpenseByName(name: String): Pair<String, String>? {
        db.rawQuery(
            "SELECT id, name FROM categories WHERE name = ? AND type = 'expense' AND isEnabled = 1 ORDER BY sortOrder ASC LIMIT 1",
            arrayOf(name)
        ).use { cursor ->
            if (cursor.moveToFirst()) {
                return Pair(cursor.getString(0), cursor.getString(1) ?: name)
            }
        }
        return null
    }

    override fun findFirstEnabledExpense(): Pair<String, String>? {
        db.rawQuery(
            "SELECT id, name FROM categories WHERE type = 'expense' AND isEnabled = 1 ORDER BY sortOrder ASC LIMIT 1",
            null
        ).use { cursor ->
            if (cursor.moveToFirst()) {
                return Pair(cursor.getString(0), cursor.getString(1) ?: "Expense")
            }
        }
        return null
    }

    override fun findAnyExpense(): Pair<String, String>? {
        db.rawQuery(
            "SELECT id, name FROM categories WHERE type = 'expense' ORDER BY sortOrder ASC LIMIT 1",
            null
        ).use { cursor ->
            if (cursor.moveToFirst()) {
                return Pair(cursor.getString(0), cursor.getString(1) ?: "Expense")
            }
        }
        return null
    }
}

class ExpenseCategoryResolver {

    companion object {
        private val PREFERRED_NAMES = listOf("信用卡", "其他")
    }

    fun resolve(
        lookup: CategoryLookup,
        ruleCategoryId: String?,
        defaultCategoryId: String?
    ): Pair<String, String> {
        val candidateIds = listOfNotNull(
            ruleCategoryId?.takeIf { it.isNotBlank() },
            defaultCategoryId?.takeIf { it.isNotBlank() }
        )
        for (id in candidateIds) {
            lookup.findEnabledExpenseById(id)?.let { return it }
        }

        for (name in PREFERRED_NAMES) {
            lookup.findEnabledExpenseByName(name)?.let { return it }
        }

        return lookup.findFirstEnabledExpense()
            ?: lookup.findAnyExpense()
            ?: Pair("expense_default", "Expense")
    }
}
