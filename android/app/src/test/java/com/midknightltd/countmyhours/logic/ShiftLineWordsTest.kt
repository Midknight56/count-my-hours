package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*
import kotlin.test.*

/**
 * A model answer for a line written in words ("from eight in the morning until quarter to five in the afternoon, forty
 * five minute lunch") is accepted when its times and break are provable from the user's own words. On a Pixel the cloud
 * read of such a line was rejected by these checks twice: they only knew digits. A wrong time is still refused.
 */
class ShiftLineWordsTest {
    private val today = "2026-11-24"
    private val zone = "-05:00"

    private fun check(line: String, ref: String, start: String, end: String, pause: Int, from: String, to: String, why: String? = null) =
        checkShiftLine(line, buildJsonObject {
            put("shifts", JsonArray(listOf(buildJsonObject {
                put("day_ref", ref); put("start", start); put("end", end); put("break_min", pause)
                put("quotes", buildJsonObject { put("start", from); put("end", to); if (why != null) put("break_min", why) })
            })))
        }, today, zone)

    private fun only(rows: List<JsonObject>?) = assertNotNull(rows).single().let { it.str("start").substring(11, 16) + "-" + it.str("end").substring(11, 16) + "/" + it["unpaid_break_min"] }

    @Test fun theLineFromThePixelWalk() {
        val line = "Tuesday I worked from eight in the morning until quarter to five in the afternoon, forty five minute lunch"
        assertEquals("08:00-16:45/45", only(check(line, "Tuesday", "08:00", "16:45", 45, "eight in the morning", "quarter to five in the afternoon", "forty five minute lunch")))
    }

    @Test fun timesInWords() {
        assertEquals("08:30-17:00/0", only(check("Today half past eight to five", "today", "08:30", "17:00", 0, "half past eight", "five")))
        assertEquals("07:15-15:00/0", only(check("Today quarter past seven to three in the afternoon", "today", "07:15", "15:00", 0, "quarter past seven", "three in the afternoon")))
        assertEquals("10:00-18:30/0", only(check("Today ten o'clock to six thirty in the evening", "today", "10:00", "18:30", 0, "ten o'clock", "six thirty in the evening")))
        assertEquals("09:00-17:00/0", only(check("Today nine to five", "today", "09:00", "17:00", 0, "nine", "five")))
    }

    @Test fun breaksInWords() {
        assertEquals("09:00-17:00/20", only(check("Today 9 to 5, twenty minute break", "today", "09:00", "17:00", 20, "9", "5", "twenty minute break")))
        assertEquals("09:00-17:00/45", only(check("Today 9 to 5, forty-five minutes off", "today", "09:00", "17:00", 45, "9", "5", "forty-five minutes off")))
    }

    @Test fun aWrongTimeInWordsIsStillRefused() {
        assertNull(check("Today eight in the morning to five", "today", "09:00", "17:00", 0, "eight in the morning", "five"))
        assertNull(check("Today nine to quarter to five", "today", "09:00", "17:45", 0, "nine", "quarter to five"))
        assertNull(check("Today nine to five, twenty minute break", "today", "09:00", "17:00", 30, "nine", "five", "twenty minute break"))
        assertNull(check("Today worked a long day", "today", "08:00", "17:00", 0, "eight", "five"))
    }

    @Test fun afternoonWordsAreNotMorning() {
        assertNull(check("Today eight in the evening to ten", "today", "08:00", "10:00", 0, "eight in the evening", "ten"))
        assertNull(check("Today eight in the evening to ten", "today", "08:00", "10:00", 0, "eight", "ten"))
    }
}
