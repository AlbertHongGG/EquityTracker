package com.jasonhong.equity_tracker.paymentcapture

import android.content.Context
import android.util.Log
import org.json.JSONArray

class CaptureConfigStore {

    companion object {
        private const val TAG = "CaptureConfigStore"
        private const val PREFS_NAME = "FlutterSharedPreferences"

        private const val KEY_ENABLED = "flutter.payment_capture_enabled"
        private const val KEY_NOTIFY = "flutter.payment_capture_notify_on_success"
        private const val KEY_DEFAULT_CATEGORY_ID = "flutter.payment_capture_default_category_id"
        private const val KEY_RULES_V1 = "flutter.payment_capture_rules_v1"
    }

    fun load(context: Context): CaptureConfig {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val isEnabled = prefs.getBoolean(KEY_ENABLED, true)
        val notifyOnSuccess = prefs.getBoolean(KEY_NOTIFY, true)
        val defaultCategoryId = prefs.getString(KEY_DEFAULT_CATEGORY_ID, null)
        val rulesJson = prefs.getString(KEY_RULES_V1, null)

        val rules = if (!rulesJson.isNullOrEmpty()) {
            parseRules(rulesJson)
        } else {
            emptyList()
        }

        return CaptureConfig(
            isEnabled = isEnabled,
            notifyOnSuccess = notifyOnSuccess,
            defaultCategoryId = defaultCategoryId,
            rules = rules
        )
    }

    private fun parseRules(jsonStr: String): List<CaptureRule> {
        val list = mutableListOf<CaptureRule>()
        try {
            val array = JSONArray(jsonStr)
            for (i in 0 until array.length()) {
                val obj = array.getJSONObject(i)
                list.add(
                    CaptureRule(
                        id = obj.getString("id"),
                        name = obj.getString("name"),
                        matchPolicy = MatchPolicy.fromWireValue(obj.optString("matchPolicy")),
                        packageNames = toStringList(obj.optJSONArray("packageNames")),
                        titleKeywords = toStringList(obj.optJSONArray("titleKeywords")),
                        bodyKeywords = toStringList(obj.optJSONArray("bodyKeywords")),
                        excludeKeywords = toStringList(obj.optJSONArray("excludeKeywords")),
                        transactionTitle = obj.getString("transactionTitle"),
                        categoryId = if (obj.isNull("categoryId")) null else obj.optString("categoryId"),
                        currencyCode = if (obj.isNull("currencyCode")) null else obj.optString("currencyCode"),
                        isEnabled = obj.optBoolean("isEnabled", true)
                    )
                )
            }
        } catch (e: Exception) {
            Log.e(TAG, "Failed to parse payment_capture_rules_v1", e)
            return emptyList()
        }
        return list
    }

    private fun toStringList(array: JSONArray?): List<String> {
        if (array == null) return emptyList()
        return List(array.length()) { index -> array.optString(index) }
            .filter { it.isNotEmpty() }
    }
}
