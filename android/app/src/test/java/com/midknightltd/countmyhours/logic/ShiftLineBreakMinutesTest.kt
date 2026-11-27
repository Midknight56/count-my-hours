package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class ShiftLineBreakMinutesTest {
    private val today = "2026-10-14"
    private val zone = "America/Halifax"

    private fun check(
        line: String,
        startQuote: String = "8am",
        endQuote: String = "4pm",
        minutes: Int = 30,
        breakQuote: String? = null,
        start: String = "08:00",
        end: String = "16:00",
    ) = checkShiftLine(line, buildJsonObject {
        putJsonArray("shifts") {
            addJsonObject {
                put("day_ref", "today")
                put("start", start)
                put("end", end)
                put("break_min", minutes)
                putJsonObject("quotes") {
                    put("start", startQuote)
                    put("end", endQuote)
                    if (breakQuote != null) put("break_min", breakQuote)
                }
            }
        }
    }, today, zone, deviceAnswer = true)

    private fun expected(start: String, end: String, minutes: Int) = listOf(buildJsonObject {
        put("date", today)
        put("start", "${today}T$start:00-03:00")
        put("end", "${today}T$end:00-03:00")
        put("unpaid_break_min", minutes)
    })

    @Test fun reads30mInTheBreakQuote() {
        assertEquals(expected("08:00", "16:00", 30), check("⏰ 8am ➡ 4pm 🍔 30m", breakQuote = "30m"))
    }

    @Test fun requiresAnAttachedMInAMatchingBreakQuote() {
        assertNull(check("8am to 4pm, 30m"))
        assertNull(check("8am to 4pm, 30 m", breakQuote = "30 m"))
        assertNull(check("8am to 4pm, 30m", minutes = 20, breakQuote = "30m"))
    }

    @Test fun refusesMInEitherTimeQuote() {
        assertNull(check("8m to 4pm", startQuote = "8m", minutes = 0))
        assertNull(check("8am to 4m", endQuote = "4m", minutes = 0))
    }

    @Test fun keepsExistingBreakForms() {
        for ((quote, minutes) in listOf("30 min" to 30, "half hour" to 30, "an hour lunch" to 60)) {
            assertEquals(expected("08:00", "16:00", minutes), check("8am to 4pm, $quote", minutes = minutes, breakQuote = quote))
        }
    }

    @Test fun keepsTheEmptyReplyForTwoAmbiguousRanges() {
        val answer = buildJsonObject { putJsonArray("shifts") {} }
        assertEquals(emptyList(), checkShiftLine("9-1 and 2-6", answer, today, zone, deviceAnswer = true))
    }

    @Test fun readsNineToFiveWithoutABreak() {
        assertEquals(expected("09:00", "17:00", 0), check(
            "nine to five", startQuote = "nine", endQuote = "five", minutes = 0, start = "09:00", end = "17:00",
        ))
    }
}
