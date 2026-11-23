package com.midknightltd.countmyhours.logic

import java.text.DecimalFormatSymbols
import java.text.NumberFormat
import java.util.Currency
import java.util.Locale
import kotlinx.serialization.json.*
import kotlin.math.abs

fun hours(minutes: Int): String = NumberFormat.getNumberInstance(Locale.US).apply {
    maximumFractionDigits = 2
}.format(minutes / 60.0)

fun amount(cents: Int, code: String): String {
    val unit = runCatching { Currency.getInstance(code) }.getOrNull()
    val formatter = NumberFormat.getCurrencyInstance(Locale.US) as java.text.DecimalFormat
    if (unit == null) {
        formatter.decimalFormatSymbols = DecimalFormatSymbols.getInstance(Locale.US).apply {
            currencySymbol = "$code\u00a0"
        }
    } else {
        formatter.currency = unit
        if (unit.getSymbol(Locale.US) == code) {
            formatter.decimalFormatSymbols = formatter.decimalFormatSymbols.apply { currencySymbol = "$code\u00a0" }
        }
    }
    formatter.minimumFractionDigits = 2
    formatter.maximumFractionDigits = 2
    return formatter.format(cents.toBigDecimal().movePointLeft(2))
}

data class Gap(
    val state: String, val loggedMinutes: Int, val expectedGrossCents: Int, val paidMinutes: Int?,
    val gapMinutes: Int?, val gapMoneyCents: Int?, val line: String,
) {
    fun json() = buildJsonObject {
        put("state", state)
        put("logged_minutes", loggedMinutes)
        put("expected_gross_cents", expectedGrossCents)
        put("paid_minutes", paidMinutes)
        put("gap_minutes", gapMinutes)
        put("gap_money_cents", gapMoneyCents)
        put("line", line)
    }
}

fun checkGap(logged: Int, expected: Int, regular: Int?, overtime: Int?, gross: Int?, rate: Int, currency: String): Gap {
    if (regular == null || overtime == null) return Gap("cannot_tell", logged, expected, null, null, null, hoursText("s09.cannot_tell"))
    val paid = regular + overtime
    val gap = logged - paid
    val money = gross?.let { expected - it } ?: centsForMinutes(gap.toBigDecimal(), rate)
    val state = when {
        abs(gap) < 3 -> "match"
        gap > 0 -> "short"
        else -> "over"
    }
    val key = when {
        state == "match" -> "s09.match"
        money == 0 -> "s09.hours_only"
        money > 0 -> "s09.short"
        else -> "s09.over"
    }
    return Gap(state, logged, expected, paid, gap, money,
        hoursText(key, "paid" to hours(paid), "logged" to hours(logged), "money" to amount(abs(money), currency)))
}

fun roundedPay(
    shifts: List<JsonObject>, weekStart: Int, rule: OvertimeRule, rateCents: Int,
    rounding: Int, timeZone: String? = null, period: PayPeriod? = null,
): PayTotals? {
    val worked = shifts.filterNot { it.flag("planned") || it.flag("struck") }
        .map { roundShift(it, rounding, timeZone) ?: return null }.filter(::isPositiveShift)
    return payTotals(worked, weekStart, rule, rateCents, timeZone, period)
}

fun roundingLine(totals: PayTotals?, rounding: Int, currency: String): String =
    if (totals == null) hoursText("s09.rounding_unavailable")
    else hoursText("s09.rounding", "minutes" to rounding, "hours" to hours(totals.loggedMinutes),
        "money" to amount(totals.expectedGrossCents, currency))
