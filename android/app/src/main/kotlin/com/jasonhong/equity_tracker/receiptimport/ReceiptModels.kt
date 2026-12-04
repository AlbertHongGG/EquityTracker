package com.jasonhong.equity_tracker.receiptimport

import java.math.BigDecimal

enum class ReceiptImportMode {
    DEDUPLICATE,
    FORCE_INSERT;

    companion object {
        fun fromWireValue(raw: String?): ReceiptImportMode? {
            val normalized = raw?.trim()?.ifEmpty { null } ?: return null
            return values().firstOrNull { it.name == normalized }
        }
    }
}

data class ReceiptImportRequest(
    val sourceApp: String,
    val payloadsJson: String,
    val mode: ReceiptImportMode
)

data class ReceiptMerchantInfo(
    val name: String? = null,
    val taxId: String? = null,
    val address: String? = null
) {
    val normalized: ReceiptMerchantInfo
        get() = ReceiptMerchantInfo(
            name = normalizeField(name),
            taxId = normalizeField(taxId),
            address = normalizeField(address)
        )

    companion object {
        fun normalizeField(raw: String?): String? = raw?.trim()?.ifEmpty { null }
    }
}

data class ReceiptItemDto(
    val name: String,
    val amountMajor: BigDecimal,
    val quantity: Int
)

data class ReceiptPayloadDto(
    val title: String,
    val currencyCode: String? = null,
    val merchantInfo: ReceiptMerchantInfo = ReceiptMerchantInfo(),
    val dateIso: String,
    val items: List<ReceiptItemDto>,
    val idempotencyKey: String? = null
)

enum class ReceiptItemImportStatus {
    IMPORTED,
    ALREADY_EXISTS,
    FAILED
}

data class ReceiptBatchItemResult(
    val index: Int,
    val idempotencyKey: String?,
    val status: ReceiptItemImportStatus,
    val merchant: String = "",
    val currencyCode: String = "TWD",
    val totalAmountMinor: Long = 0L,
    val insertedCount: Int = 0,
    val insertedIds: List<Long> = emptyList(),
    val error: String? = null
)

data class ReceiptBatchImportResult(
    val results: List<ReceiptBatchItemResult>,
    val fatalError: String? = null
) {
    val firstInsertedId: Long?
        get() = results.firstOrNull { it.insertedIds.isNotEmpty() }?.insertedIds?.firstOrNull()

    val importedReceiptCount: Int
        get() = results.count { it.status == ReceiptItemImportStatus.IMPORTED }

    val totalInsertedTransactions: Int
        get() = results.sumOf { it.insertedCount }

    /** 依幣別分組加總本次成功匯入的最小單位金額。 */
    val importedTotalsByCurrency: Map<String, Long>
        get() {
            val map = linkedMapOf<String, Long>()
            for (item in results) {
                if (item.status == ReceiptItemImportStatus.IMPORTED && item.totalAmountMinor > 0) {
                    map[item.currencyCode] = (map[item.currencyCode] ?: 0L) + item.totalAmountMinor
                }
            }
            return map
        }
}
