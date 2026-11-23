package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class ShiftLineFixtureTest {
    @Test fun allModelLines() {
        val rows = TestShared.fixture("ai/f1_lines.json").rows("cases")
        assertEquals(41, rows.size)
        for (row in rows) assertEquals(
            row["expected"], checkShiftLine(row.str("line"), row.obj("answer"), row.str("today"), row.str("zone"))
                ?.let(::JsonArray) ?: JsonNull, row.str("name"),
        )
    }

    @Test fun refusesPartialDigitsAndChangedMeridiem() {
        fun check(line: String, start: String, end: String, from: String, to: String) =
            checkShiftLine(line, buildJsonObject {
                put("shifts", JsonArray(listOf(buildJsonObject {
                    put("day_ref", "today"); put("start", start); put("end", end); put("break_min", 0)
                    put("quotes", buildJsonObject { put("start", from); put("end", to) })
                })))
            }, "2026-03-09", "-04:00")
        assertNull(check("19:45 to 22:00", "09:45", "22:00", "9:45", "22:00"))
        assertNull(check("9 am to 5 pm", "21:00", "17:00", "9", "5"))
        assertEquals(1, check("9 pm to 5 am", "21:00", "05:00", "9", "5")?.size)
    }
}
