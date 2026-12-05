package com.jasonhong.equity_tracker.receiptimport

import android.util.Log
import com.jasonhong.equity_tracker.currency.CurrencySpec
import org.json.JSONArray
import org.json.JSONObject
import java.math.BigDecimal
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Protocol v4 收據批次 JSON 解析器。
 * 支援選填 `currency`（ISO 4217）與十進位小數 `items[].amount`（以 BigDecimal 無誤差解析）。
 */
class ReceiptPayloadParser {

    companion object {
        private const val TAG = "ReceiptPayloadParser"
        private const val DEFAULT_TITLE = "收據消費"
        private const val DEFAULT_ITEM_NAME = "未知名稱"

        private val ISO_DATE_FORMATTER: DateTimeFormatter =
            DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US)
    }

    fun parseBatchJson(rawJsonArray: String): Result<List<Result<ReceiptPayloadDto>>> {
        return try {
            val array = JSONArray(rawJsonArray)
            val parsed = ArrayList<Result<ReceiptPayloadDto>>(array.length())
            for (i in 0 until array.length()) {
                val obj = array.optJSONObject(i)
                if (obj == null) {
                    parsed.add(Result.failure(IllegalArgumentException("Index $i is not a valid JSON object")))
                    continue
                }
                val dto = parseJsonObject(obj)
                if (dto == null) {
                    parsed.add(Result.failure(IllegalArgumentException("Index $i failed to parse")))
                } else if (dto.items.isEmpty()) {
                    parsed.add(Result.failure(IllegalArgumentException("Index $i contains no items")))
                } else {
                    parsed.add(Result.success(dto))
                }
            }
            Result.success(parsed)
        } catch (e: Exception) {
            Log.e(TAG, "Failed to parse batch receipt JSON array", e)
            Result.failure(e)
        }
    }

    private fun parseJsonObject(json: JSONObject): ReceiptPayloadDto? {
        return try {
            val idempotencyKey = json.optNullableString("idempotencyKey")
            val rawCurrency = json.optNullableString("currency")
            val currencyCode = if (rawCurrency != null) {
                CurrencySpec.tryResolve(rawCurrency)?.code
                    ?: throw IllegalArgumentException("Unsupported currency: $rawCurrency")
            } else {
                null
            }

            val merchantInfoObj = json.optJSONObject("merchantInfo")
            val merchantInfo = if (merchantInfoObj != null) {
                ReceiptMerchantInfo(
                    name = merchantInfoObj.optNullableString("name"),
                    taxId = merchantInfoObj.optNullableString("taxId"),
                    address = merchantInfoObj.optNullableString("address")
                ).normalized
            } else {
                ReceiptMerchantInfo()
            }

            val title = json.optNullableString("title")
                ?: merchantInfo.name
                ?: DEFAULT_TITLE

            val dateIso = normalizeIsoDate(json.optNullableString("date"))

            val items = mutableListOf<ReceiptItemDto>()
            val itemsArray = json.optJSONArray("items")
            if (itemsArray != null) {
                for (i in 0 until itemsArray.length()) {
                    val itemObj = itemsArray.optJSONObject(i) ?: continue
                    val name = itemObj.optNullableString("name") ?: DEFAULT_ITEM_NAME
                    val rawAmount = itemObj.opt("amount")
                    val amountMajor = validateItemAmount(parseBigDecimal(rawAmount), name)
                    val rawQty = itemObj.optInt("quantity", 1)
                    val quantity = if (rawQty > 0) rawQty else 1

                    items.add(
                        ReceiptItemDto(
                            name = name,
                            amountMajor = amountMajor,
                            quantity = quantity
                        )
                    )
                }
            }

            ReceiptPayloadDto(
                title = title,
                currencyCode = currencyCode,
                merchantInfo = merchantInfo,
                dateIso = dateIso,
                items = items,
                idempotencyKey = idempotencyKey
            )
        } catch (e: Exception) {
            Log.e(TAG, "Failed to parse receipt JSON object", e)
            null
        }
    }

    internal fun validateItemAmount(amountMajor: BigDecimal, itemName: String): BigDecimal {
        if (amountMajor < BigDecimal.ZERO) {
            throw IllegalArgumentException("Negative item amount is not allowed: $amountMajor ($itemName)")
        }
        return amountMajor
    }

    internal fun normalizeIsoDate(
        raw: String?,
        fallbackNow: LocalDateTime = LocalDateTime.now()
    ): String {
        val cleaned = raw?.trim()?.replace("/", "-").orEmpty()
        if (cleaned.isNotEmpty()) {
            val normalized = when {
                Regex("""^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}$""").matches(cleaned) -> cleaned
                Regex("""^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$""").matches(cleaned) -> "$cleaned.000"
                Regex("""^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}$""").matches(cleaned) ->
                    cleaned.replaceFirst(Regex("""\s+"""), "T") + ".000"
                Regex("""^\d{4}-\d{2}-\d{2}\s+\d{2}:\d{2}$""").matches(cleaned) ->
                    cleaned.replaceFirst(Regex("""\s+"""), "T") + ":00.000"
                Regex("""^\d{4}-\d{2}-\d{2}$""").matches(cleaned) -> "${cleaned}T00:00:00.000"
                else -> runCatching {
                    LocalDateTime.parse(cleaned, DateTimeFormatter.ISO_DATE_TIME).format(ISO_DATE_FORMATTER)
                }.getOrNull()
            }
            if (normalized != null) return normalized
        }
        return fallbackNow.format(ISO_DATE_FORMATTER)
    }

    private fun parseBigDecimal(raw: Any?): BigDecimal {
        return when (raw) {
            is BigDecimal -> raw
            is Number -> BigDecimal(raw.toString())
            is String -> raw.trim().replace(",", "").toBigDecimalOrNull() ?: BigDecimal.ZERO
            else -> BigDecimal.ZERO
        }
    }

    private fun JSONObject.optNullableString(key: String): String? {
        if (!has(key) || isNull(key)) return null
        return optString(key, "").trim().ifEmpty { null }
    }
}
