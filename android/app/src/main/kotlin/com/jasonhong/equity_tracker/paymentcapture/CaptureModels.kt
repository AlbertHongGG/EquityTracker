package com.jasonhong.equity_tracker.paymentcapture

import java.math.BigDecimal

enum class MatchPolicy(val wireValue: String) {
    PACKAGE_OR_TITLE("packageOrTitle"),
    PACKAGE_AND_TITLE("packageAndTitle");

    companion object {
        fun fromWireValue(raw: String?): MatchPolicy {
            return entries.firstOrNull { it.wireValue == raw } ?: PACKAGE_OR_TITLE
        }
    }
}

data class RawNotificationEvent(
    val key: String,
    val packageName: String,
    val title: String,
    val body: String,
    val timestamp: Long
)

data class CaptureRule(
    val id: String,
    val name: String,
    val matchPolicy: MatchPolicy,
    val packageNames: List<String>,
    val titleKeywords: List<String>,
    val bodyKeywords: List<String>,
    val excludeKeywords: List<String>,
    val transactionTitle: String,
    val categoryId: String?,
    val currencyCode: String? = null,
    val isEnabled: Boolean
)

data class GlobalKeywordPolicy(
    val bodyKeywords: List<String> = emptyList(),
    val excludeKeywords: List<String> = emptyList()
)

data class CaptureConfig(
    val isEnabled: Boolean,
    val notifyOnSuccess: Boolean,
    val defaultCategoryId: String?,
    val globalKeywords: GlobalKeywordPolicy = GlobalKeywordPolicy(),
    val rules: List<CaptureRule>
)

data class ParsedAmount(
    val currencyCode: String?,
    val amountMajor: BigDecimal
)

data class CapturedExpense(
    val ruleId: String,
    val ruleName: String,
    val transactionTitle: String,
    val currencyCode: String,
    val amountMinor: Long,
    val categoryId: String?,
    val timestamp: Long,
    val rawBody: String
)

data class InsertedExpense(
    val id: Long,
    val title: String,
    val currencyCode: String,
    val amountMinor: Long,
    val categoryId: String,
    val categoryName: String,
    val dateIso: String
)
