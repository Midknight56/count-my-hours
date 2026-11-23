package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*
import kotlin.test.*

internal fun JsonObject.str(key: String) = getValue(key).jsonPrimitive.content
internal fun JsonObject.num(key: String) = getValue(key).jsonPrimitive.int
internal fun JsonObject.opt(key: String) = getValue(key).jsonPrimitive.contentOrNull
internal fun JsonObject.obj(key: String) = getValue(key).jsonObject
internal fun JsonObject.rows(key: String) = getValue(key).jsonArray.map { it.jsonObject }
internal fun JsonObject.work(): JsonObject = buildJsonObject {
    put("start", "${str("date")}T${str("start")}:00-05:00")
    put("end", "${str("date")}T${str("end")}:00-05:00")
    put("unpaid_break_min", 0)
}
internal fun assertFields(expected: JsonObject, actual: JsonObject, name: String = "") {
    expected.forEach { (key, value) -> assertEquals(value, actual[key], "$name [$key]") }
}

class PayFixtureTest {
    private val fx = TestShared.fixture("logic/pay.json")
    private val none = OvertimeRule("none")

    @BeforeTest fun resources() = TestShared.install()

    @Test fun lengthsAndPeriods() {
        for (row in fx.rows("time")) assertEquals(row.opt("minutes")?.toInt(), shiftMinutes(row.obj("shift")), row.str("name"))
        for (row in fx.rows("periods")) assertEquals(
            row.obj("period"), periodFor(row.str("date"), row.str("kind"), row.str("anchor"))?.json(), row.str("name"),
        )
        for (row in fx.rows("days")) assertEquals(row.opt("date"), resolveDayRef(row.str("ref"), row.str("today")), row.str("name"))
    }

    @Test fun overtimeAndWeekBoundary() {
        for (row in fx.rows("overtime")) assertFields(row.obj("totals"),
            payTotals(row.rows("shifts").map { it.work() }, 1, OvertimeRule.from(row.obj("rule")), row.num("rate_cents")).json(), row.str("name"))
        for ((key, day, zone) in listOf(Triple("week_split", 1, null), Triple("clock_week_split", 0, "America/New_York"))) {
            val row = fx.obj(key)
            assertEquals(row["weeks"], payTotals(listOf(row.obj("shift")), day, none, 1500, zone).json()["weeks"])
        }
        val night = fx.obj("week_split").obj("shift") + ("unpaid_break_min" to JsonPrimitive(31))
        // The shared split rounds cumulative work of 104.5 minutes up at midnight.
        assertEquals(listOf(105, 104), payTotals(listOf(JsonObject(night)), 1, none, 1500).weeks.map { it.loggedMinutes })
        val shifts = listOf("2026-03-02" to "16:00", "2026-03-03" to "16:30").map { (date, end) ->
            buildJsonObject { put("date", date); put("start", "08:00"); put("end", end) }.work()
        }
        val totals = payTotals(shifts, 1, OvertimeRule("weekly", 8.0, 1.5), 1500, period = PayPeriod("2026-03-03", "2026-03-16"))
        assertEquals(listOf(510, 0, 510, 19125), listOf(totals.loggedMinutes, totals.regularMinutes, totals.overtimeMinutes, totals.expectedGrossCents))
    }

    @Test fun gapAndRounding() {
        for (row in fx.rows("gap")) assertFields(row.obj("verdict"), checkGap(
            row.num("logged"), row.num("expected"), row.opt("paid")?.toInt(), row.opt("overtime")?.toInt(),
            row.opt("gross")?.toInt(), 1500, "USD",
        ).json(), row.str("name"))
        val round = fx.obj("rounding")
        val shifts = round.rows("shifts").map { it.work() }
        assertFields(round.obj("exact"), payTotals(shifts, 1, none, 1500).json())
        val rounded = assertNotNull(roundedPay(shifts, 1, none, 1500, round.num("rounding_min")))
        assertFields(round.obj("rounded"), rounded.json())
        assertEquals("With 15 min rounding: 8 h, \$120.00.", roundingLine(rounded, 15, "USD"))
        val tiny = buildJsonObject { put("date", "2026-03-02"); put("start", "09:02"); put("end", "09:04") }.work()
        assertEquals(0, assertNotNull(roundedPay(listOf(tiny), 1, none, 1500, 15)).loggedMinutes)
    }
}
