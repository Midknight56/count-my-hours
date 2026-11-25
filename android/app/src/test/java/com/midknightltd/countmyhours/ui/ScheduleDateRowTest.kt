package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.countmyhours.logic.TestShared
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals

/** On a phone both rows of a read schedule showed "Date  Date": no date, and nothing that said so. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w390dp-h900dp-xhdpi")
class ScheduleDateRowTest {
    @get:Rule val rule = createComposeRule()

    @Before fun setUp() = TestShared.install()

    private fun row(day: String) = buildJsonObject { put("day", day); put("start", "09:00"); put("end", "17:00") }

    /** The columns head with "Mon 11/30": the phone model is asked for the date there, not the weekday alone. */
    @Test fun thePhoneIsAskedForTheColumnsDate() {
        val shape = com.midknightltd.countmyhours.logic.Shared.text("prompts/f2_schedule_device.txt")
        kotlin.test.assertTrue(shape.contains("the weekday and the date written at the top of that column"), shape)
    }

    @Test fun aReadScheduleRowCarriesItsDate() {
        assertEquals("2026-11-30", scheduleFields(row("Mon 11/30"), "2026-11-25").date)
        assertEquals("2026-12-01", scheduleFields(row("Tue 12/1"), "2026-11-25").date)
        assertEquals("09:00", scheduleFields(row("Mon 11/30"), "2026-11-25").start)
        assertEquals("", scheduleFields(row("Mon"), "2026-11-25").date)
    }

    @Test fun aRowWithNoDateSaysSo() {
        rule.setContent { ProvideAppPalette { ShiftEditor(scheduleFields(row("Mon"), "2026-11-25"), "s04", "2026-11-25") {} } }
        rule.onNodeWithText(S("common.real_date"), substring = true).assertIsDisplayed()
        // The row's name, once: not the name again where the date belongs.
        rule.onAllNodesWithText(S("s04.date"), useUnmergedTree = true).assertCountEquals(1)
    }

    @Test fun aRowWithADateShowsIt() {
        rule.setContent { ProvideAppPalette { ShiftEditor(scheduleFields(row("Mon 11/30"), "2026-11-25"), "s04", "2026-11-25") {} } }
        rule.onNodeWithText(S("common.real_date"), substring = true).assertDoesNotExist()
        rule.onNodeWithText("Nov 30", substring = true).assertIsDisplayed()
    }
}
