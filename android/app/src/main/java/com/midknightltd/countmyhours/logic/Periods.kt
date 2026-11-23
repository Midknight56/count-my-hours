package com.midknightltd.countmyhours.logic

import java.time.YearMonth
import java.time.temporal.ChronoUnit
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

data class PayPeriod(val start: String, val end: String) {
    fun json() = buildJsonObject { put("start", start); put("end", end) }
    operator fun contains(day: String) = day in start..end
}

val periodKinds = listOf("weekly", "biweekly", "semimonthly", "monthly")

fun periodFor(date: String, kind: String, anchor: String): PayPeriod? {
    val day = calendarDay(date) ?: return null
    val first = calendarDay(anchor) ?: return null
    if (kind !in periodKinds) return null
    if (kind == "weekly" || kind == "biweekly") {
        val days = if (kind == "weekly") 7L else 14L
        val start = first.plusDays(Math.floorDiv(ChronoUnit.DAYS.between(first, day), days) * days)
        return PayPeriod(start.toString(), start.plusDays(days - 1).toString())
    }
    val month = YearMonth.from(day)
    if (kind == "semimonthly") {
        return if (day.dayOfMonth <= 15) PayPeriod(month.atDay(1).toString(), month.atDay(15).toString())
        else PayPeriod(month.atDay(16).toString(), month.atEndOfMonth().toString())
    }
    fun atMonth(m: YearMonth) = m.atDay(minOf(first.dayOfMonth, m.lengthOfMonth()))
    val startMonth = if (day < atMonth(month)) month.minusMonths(1) else month
    return PayPeriod(atMonth(startMonth).toString(), atMonth(startMonth.plusMonths(1)).minusDays(1).toString())
}
