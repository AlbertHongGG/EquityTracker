package com.jasonhong.equity_tracker.currency

import android.content.Context
import java.math.BigDecimal
import java.math.RoundingMode
import java.text.NumberFormat
import java.util.Currency
import java.util.Locale

data class CurrencyDefinition(
    val code: String,
    val symbol: String,
    val minorUnitDigits: Int
)

/**
 * 與 Dart `CurrencyRegistry` 100% 對齊的 ISO 4217 幣別規格與精確計算工具。
 */
object CurrencySpec {
    private const val PREFS_NAME = "FlutterSharedPreferences"
    private const val KEY_PRIMARY_CURRENCY = "flutter.primary_currency_code"
    const val DEFAULT_PRIMARY_CODE = "TWD"

    private val supported: Map<String, CurrencyDefinition> = listOf(
        CurrencyDefinition("TWD", "NT$", 0),
        CurrencyDefinition("JPY", "¥", 0),
        CurrencyDefinition("USD", "US$", 2),
        CurrencyDefinition("EUR", "€", 2),
        CurrencyDefinition("KRW", "₩", 0),
        CurrencyDefinition("GBP", "£", 2),
        CurrencyDefinition("HKD", "HK$", 2),
        CurrencyDefinition("SGD", "S$", 2),
        CurrencyDefinition("AUD", "A$", 2),
        CurrencyDefinition("CNY", "CN¥", 2),
        CurrencyDefinition("THB", "฿", 2)
    ).associateBy { it.code }

    fun tryResolve(rawCode: String?): CurrencyDefinition? {
        val normalized = rawCode?.trim()?.uppercase(Locale.US) ?: return null
        return supported[normalized]
    }

    fun resolveOrDefault(rawCode: String?, fallbackCode: String = DEFAULT_PRIMARY_CODE): CurrencyDefinition {
        return tryResolve(rawCode)
            ?: tryResolve(fallbackCode)
            ?: supported.getValue(DEFAULT_PRIMARY_CODE)
    }

    fun readPrimaryCurrencyCode(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val raw = prefs.getString(KEY_PRIMARY_CURRENCY, null)
        return resolveOrDefault(raw).code
    }

    fun majorToMinorUnits(major: BigDecimal, currencyCode: String): Long {
        val def = resolveOrDefault(currencyCode)
        return major
            .setScale(def.minorUnitDigits, RoundingMode.HALF_UP)
            .movePointRight(def.minorUnitDigits)
            .longValueExact()
    }

    fun formatMinorUnits(minorUnits: Long, currencyCode: String): String {
        val def = resolveOrDefault(currencyCode)
        val major = BigDecimal.valueOf(minorUnits).movePointLeft(def.minorUnitDigits)
        val nf = NumberFormat.getNumberInstance(Locale.US).apply {
            minimumFractionDigits = def.minorUnitDigits
            maximumFractionDigits = def.minorUnitDigits
            isGroupingUsed = true
        }
        return "${def.symbol}${nf.format(major)}"
    }
}
