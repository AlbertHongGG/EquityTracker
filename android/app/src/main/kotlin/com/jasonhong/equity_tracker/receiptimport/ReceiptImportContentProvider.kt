package com.jasonhong.equity_tracker.receiptimport

import android.content.ContentProvider
import android.content.ContentValues
import android.database.Cursor
import android.net.Uri
import android.os.Bundle
import org.json.JSONArray
import org.json.JSONObject

/**
 * 多來源無頭批次收據匯入 ContentProvider (Protocol v3)。
 *
 * 契約：
 * - Authority: com.jasonhong.equitytracker.receipt.import
 * - Method: import_receipts_batch
 * - Input Bundle:
 *   - schema_version: Int (必填，必須為 3)
 *   - payloads_json: String (必填，標準 Protocol v3 JSON Array)
 *   - import_mode: String (必填，"DEDUPLICATE" | "FORCE_INSERT")
 *   - source_app: String? (選填，僅於 callingPackage 無法取得時作為備援)
 * - Output Bundle:
 *   - status: "OK" | "ERROR"
 *   - error_message: String?
 *   - results_json: String (JSON Array of { index, idempotencyKey, status, insertedCount, error })
 */
class ReceiptImportContentProvider : ContentProvider() {

    companion object {
        const val METHOD_IMPORT_BATCH = "import_receipts_batch"
        const val SUPPORTED_SCHEMA_VERSION = 3

        const val KEY_SCHEMA_VERSION = "schema_version"
        const val KEY_PAYLOADS_JSON = "payloads_json"
        const val KEY_IMPORT_MODE = "import_mode"
        const val KEY_SOURCE_APP_FALLBACK = "source_app"

        const val KEY_STATUS = "status"
        const val KEY_ERROR_MESSAGE = "error_message"
        const val KEY_RESULTS_JSON = "results_json"

        const val STATUS_OK = "OK"
        const val STATUS_ERROR = "ERROR"
    }

    override fun onCreate(): Boolean = true

    override fun call(method: String, arg: String?, extras: Bundle?): Bundle {
        val ctx = context ?: return errorBundle("Provider context unavailable")
        if (method != METHOD_IMPORT_BATCH) {
            return errorBundle("Unsupported method: $method")
        }
        if (extras == null) {
            return errorBundle("Missing request extras")
        }

        if (!extras.containsKey(KEY_SCHEMA_VERSION)) {
            return errorBundle("Missing required extra: $KEY_SCHEMA_VERSION (expected: $SUPPORTED_SCHEMA_VERSION)")
        }
        val schemaVersion = extras.getInt(KEY_SCHEMA_VERSION, -1)
        if (schemaVersion != SUPPORTED_SCHEMA_VERSION) {
            return errorBundle("Unsupported $KEY_SCHEMA_VERSION: $schemaVersion (expected: $SUPPORTED_SCHEMA_VERSION)")
        }

        val payloadsJson = extras.getString(KEY_PAYLOADS_JSON)
        if (payloadsJson.isNullOrBlank()) {
            return errorBundle("Missing required extra: $KEY_PAYLOADS_JSON")
        }

        val rawImportMode = extras.getString(KEY_IMPORT_MODE)
        val importMode = ReceiptImportMode.fromWireValue(rawImportMode)
            ?: return errorBundle("Missing or invalid $KEY_IMPORT_MODE: ${rawImportMode ?: "null"}")

        val trustedSourceApp = callingPackage?.takeIf { it.isNotBlank() }
            ?: extras.getString(KEY_SOURCE_APP_FALLBACK)?.takeIf { it.isNotBlank() }
            ?: "unknown"

        val request = ReceiptImportRequest(
            sourceApp = trustedSourceApp,
            payloadsJson = payloadsJson,
            mode = importMode
        )

        val batchResult = ReceiptImportPipeline.getInstance(ctx).processBatch(request)
        if (batchResult.fatalError != null) {
            return errorBundle(batchResult.fatalError)
        }

        val resultsArray = JSONArray()
        for (item in batchResult.results) {
            val obj = JSONObject().apply {
                put("index", item.index)
                put("idempotencyKey", item.idempotencyKey ?: JSONObject.NULL)
                put("status", item.status.name)
                put("insertedCount", item.insertedCount)
                put("error", item.error ?: JSONObject.NULL)
            }
            resultsArray.put(obj)
        }

        return Bundle().apply {
            putString(KEY_STATUS, STATUS_OK)
            putString(KEY_RESULTS_JSON, resultsArray.toString())
        }
    }

    private fun errorBundle(message: String): Bundle {
        return Bundle().apply {
            putString(KEY_STATUS, STATUS_ERROR)
            putString(KEY_ERROR_MESSAGE, message)
        }
    }

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?
    ): Cursor? = null

    override fun getType(uri: Uri): String? = null

    override fun insert(uri: Uri, values: ContentValues?): Uri? = null

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int = 0

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?
    ): Int = 0
}
