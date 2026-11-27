package com.midknightltd.countmyhours.ui

import com.midknightltd.countmyhours.logic.weekOf
import org.junit.Assert.assertEquals
import org.junit.Test

/** Week opens where the saved shifts are, as on web (a judge in December with the November shifts). */
class OpeningWeekTest {
    private val november = listOf("2026-11-02", "2026-11-03", "2026-11-09", "2026-11-10")
    private fun open(today: String, dates: List<String>) = openingWeek(today, dates) { weekOf(it, 1) }

    @Test fun novemberShiftsShowInDecember() = assertEquals("2026-11-09", open("2026-12-03", november))
    @Test fun thisWeekWithAShiftStays() = assertEquals("2026-11-30", open("2026-12-03", november + "2026-12-01"))
    @Test fun noShiftsOrOnlyFutureStays() {
        assertEquals("2026-11-30", open("2026-12-03", emptyList()))
        assertEquals("2026-11-30", open("2026-12-03", listOf("2026-12-20")))
    }
}
