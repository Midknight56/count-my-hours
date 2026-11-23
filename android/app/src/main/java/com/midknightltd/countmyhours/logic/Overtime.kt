package com.midknightltd.countmyhours.logic

import java.math.BigDecimal
import java.math.RoundingMode
import kotlinx.serialization.json.*
import kotlin.math.roundToInt

data class OvertimeRule(val kind: String, val thresholdHours: Double = 0.0, val multiplier: Double = 1.0) {
    fun json() = buildJsonObject {
        put("kind", kind)
        if (kind != "none") {
            put("threshold_hours", thresholdHours)
            put("multiplier", multiplier)
        }
    }

    companion object {
        fun from(json: JsonObject) = OvertimeRule(
            json.word("kind").orEmpty(), json.word("threshold_hours")?.toDoubleOrNull() ?: 0.0,
            json.word("multiplier")?.toDoubleOrNull() ?: 1.0,
        )
    }
}

data class WorkWeek(val start: String, val loggedMinutes: Int, val regularMinutes: Int, val overtimeMinutes: Int) {
    fun json() = buildJsonObject {
        put("start", start)
        put("logged_minutes", loggedMinutes)
        put("regular_minutes", regularMinutes)
        put("overtime_minutes", overtimeMinutes)
    }
}

data class PayTotals(val weeks: List<WorkWeek>, val expectedGrossCents: Int) {
    val loggedMinutes = weeks.sumOf { it.loggedMinutes }
    val regularMinutes = weeks.sumOf { it.regularMinutes }
    val overtimeMinutes = weeks.sumOf { it.overtimeMinutes }

    fun json() = buildJsonObject {
        put("logged_minutes", loggedMinutes)
        put("regular_minutes", regularMinutes)
        put("overtime_minutes", overtimeMinutes)
        put("expected_gross_cents", expectedGrossCents)
        put("weeks", JsonArray(weeks.map { it.json() }))
    }
}

internal fun centsForMinutes(minutes: BigDecimal, rateCents: Int): Int =
    (minutes * rateCents.toBigDecimal()).divide(60.toBigDecimal(), 0, RoundingMode.HALF_UP).intValueExact()

fun payTotals(
    shifts: List<JsonObject>, weekStart: Int, rule: OvertimeRule, rateCents: Int,
    timeZone: String? = null, period: PayPeriod? = null,
): PayTotals {
    require(weekStart in 0..6 && rateCents >= 0)
    require(rule.kind in listOf("none", "weekly", "daily"))
    require(rule.thresholdHours.isFinite() && rule.thresholdHours >= 0 && rule.multiplier.isFinite() && rule.multiplier >= 0)
    val days = sortedMapOf<String, Int>()
    for (shift in shifts) {
        if (shift.flag("planned") || shift.flag("struck")) continue
        for ((date, minutes) in requireNotNull(splitShiftDays(shift, timeZone))) {
            days[date] = (days[date] ?: 0) + minutes
        }
    }
    val weeks = linkedMapOf<String, WorkWeek>()
    val threshold = if (rule.kind == "none") Int.MAX_VALUE else (rule.thresholdHours * 60).roundToInt()
    var priorWeek = ""
    var priorMinutes = 0
    for ((date, logged) in days) {
        val start = weekOf(date, weekStart)
        if (priorWeek != start) priorMinutes = 0
        val available = if (rule.kind == "weekly") maxOf(0, threshold - priorMinutes) else threshold
        val regular = minOf(logged, available)
        priorWeek = start
        priorMinutes += logged
        if (period != null && date !in period) continue
        val week = weeks[start] ?: WorkWeek(start, 0, 0, 0)
        weeks[start] = WorkWeek(start, week.loggedMinutes + logged, week.regularMinutes + regular, week.overtimeMinutes + logged - regular)
    }
    val multiplier = if (rule.kind == "none") BigDecimal.ONE else rule.multiplier.toBigDecimal()
    val weighted = weeks.values.sumOf { it.regularMinutes }.toBigDecimal() +
        weeks.values.sumOf { it.overtimeMinutes }.toBigDecimal() * multiplier
    return PayTotals(weeks.values.toList(), centsForMinutes(weighted, rateCents))
}
