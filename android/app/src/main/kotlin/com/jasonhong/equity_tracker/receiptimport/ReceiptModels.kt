package com.jasonhong.equity_tracker.receiptimport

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
    val amount: Int,
    val quantity: Int
)

data class ReceiptPayloadDto(
    val title: String,
    val merchantInfo: ReceiptMerchantInfo = ReceiptMerchantInfo(),
    val dateIso: String,
    val items: List<ReceiptItemDto>,
    val idempotencyKey: String? = null
)

data class ReceiptImportResult(
    val count: Int,
    val merchant: String,
    val totalAmount: Int,
    val insertedIds: List<Long>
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
    val totalAmount: Int = 0,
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

    val totalImportedAmount: Int
        get() = results
            .filter { it.status == ReceiptItemImportStatus.IMPORTED }
            .sumOf { it.totalAmount }
}
