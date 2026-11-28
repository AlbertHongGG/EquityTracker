package com.jasonhong.equity_tracker.receiptimport

import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * Protocol v3 收據批次 JSON 解析器。
 * 僅處理標準契約欄位，不依賴任何 Android Intent / URI 機制。
 */
class ReceiptPayloadParser {

    companion object {
        private const val TAG = "ReceiptPayloadParser"
        private const val DEFAULT_TITLE = "收據消費"
        private const val DEFAULT_ITEM_NAME = "未知名稱"

        private val ISO_DATE_FORMATTER: DateTimeFormatter =
            DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US)
    }

    /**
     * 解析批次 JSON Array，保留原始輸入索引順序；單筆解析錯誤不會中斷整批解析。
     */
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

            val dateIso = json.optNullableString("date")
                ?: LocalDateTime.now().format(ISO_DATE_FORMATTER)

            val items = mutableListOf<ReceiptItemDto>()
            val itemsArray = json.optJSONArray("items")
            if (itemsArray != null) {
                for (i in 0 until itemsArray.length()) {
                    val itemObj = itemsArray.optJSONObject(i) ?: continue
                    val name = itemObj.optNullableString("name") ?: DEFAULT_ITEM_NAME
                    val amount = Math.round(itemObj.optDouble("amount", 0.0)).toInt()
                    val rawQty = itemObj.optInt("quantity", 1)
                    val quantity = if (rawQty > 0) rawQty else 1

                    items.add(ReceiptItemDto(name = name, amount = amount, quantity = quantity))
                }
            }

            ReceiptPayloadDto(
                title = title,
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

    private fun JSONObject.optNullableString(key: String): String? {
        if (!has(key) || isNull(key)) return null
        return optString(key, "").trim().ifEmpty { null }
    }
}
