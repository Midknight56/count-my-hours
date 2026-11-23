package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.*
import kotlinx.serialization.json.*

data class HoursReport(val period: PayPeriod?, val totals: PayTotals, val gap: Gap, val rounded: PayTotals?, val currency: String) {
    fun noteValues(own: String, employer: String) = mapOf(
        "NAME" to own, "EMPLOYER" to employer,
        "PERIOD" to period?.let { formatDateRange(it.start, it.end) }.orEmpty(),
        "HOURS_LOGGED" to (hours(gap.loggedMinutes) + " h"),
        "HOURS_PAID" to gap.paidMinutes?.let { hours(it) + " h" }.orEmpty(),
        "GAP_HOURS" to gap.gapMinutes?.let { hours(kotlin.math.abs(it)) + " h" }.orEmpty(),
        "GAP_MONEY" to gap.gapMoneyCents?.let { amount(kotlin.math.abs(it), currency) }.orEmpty(),
    )
}

fun stubPeriod(stub: JsonObject): PayPeriod? {
    val start = stub.word("period_start") ?: return null
    val end = stub.word("period_end") ?: return null
    return PayPeriod(start, end).takeIf { calendarDay(start) != null && calendarDay(end) != null && start <= end }
}

fun Core.hoursReport(stub: JsonObject, settings: HoursSettings, zone: String? = null): HoursReport {
    val period = stubPeriod(stub)
    val shifts = if (period == null) emptyList() else shiftRecords().map { it.shift }
    val totals = payTotals(shifts, settings.weekStart, settings.rule, settings.rateCents, zone, period)
    val gap = checkGap(totals.loggedMinutes, totals.expectedGrossCents,
        if (period != null) units(stub.word("regular_hours"), 60, 400) else null,
        if (period != null) units(stub.word("overtime_hours"), 60, 400) else null,
        units(stub.word("gross"), 100), settings.rateCents, settings.currency)
    val rounded = roundedPay(shifts, settings.weekStart, settings.rule, settings.rateCents, settings.rounding, zone, period)
    return HoursReport(period, totals, gap, rounded, settings.currency)
}

