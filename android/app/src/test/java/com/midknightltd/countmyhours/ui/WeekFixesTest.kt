package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * Cross platform bugs the redesign found: the Android Week screen disagreed with the iPhone and the board (the same
 * three the web had). The demo is the board's story (PunchSeed), today is 9 Nov 2026.
 */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w393dp-h851dp")
class WeekFixesTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    private fun week() {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE), world = FakeWorld(deviceAvailable = false, online = false),
            online = false, today = PunchSeed.DAY)
        PunchSeed.story(world.core)
        rule.setContent { CountMyHoursApp(world.core, Screen.Main(MainTab.Home)) }
        rule.waitForIdle()
    }

    @Test fun nextPaydayIsTheDayAfterThePayPeriodEnds() {
        week()
        rule.onNodeWithText("Nov 16").assertExists()
        rule.onAllNodesWithText("Nov 15").assertCountEquals(0)
    }

    @Test fun theHoursOnTheCardAreTheHoursOfTheWeekYouBrowse() {
        week()
        rule.onNodeWithTag("punch-hours").assertTextEquals("17.5")
        rule.onNodeWithContentDescription(S("s03.previous_week")).performClick()
        rule.waitForIdle()
        rule.onNodeWithTag("punch-week").assertTextEquals("Week of Nov 2")
        rule.onNodeWithTag("punch-hours").assertTextEquals("18")
        rule.onNodeWithContentDescription(S("s03.next_week")).performClick()
        rule.waitForIdle()
        rule.onNodeWithTag("punch-hours").assertTextEquals("17.5")
    }

    @Test fun theWeeksShiftsAreListedOldestFirst() {
        week()
        val rows = rule.onAllNodesWithTag("shift-row").fetchSemanticsNodes()
        assertEquals(2, rows.size)
        val first = rows[0].boundsInRoot.top
        val second = rows[1].boundsInRoot.top
        assertTrue(first < second, "the first row is at $first and the second at $second")
        rule.onAllNodesWithTag("shift-row")[0].assert(hasAnyDescendant(hasText("Nov 9")))
        rule.onAllNodesWithTag("shift-row")[1].assert(hasAnyDescendant(hasText("Nov 10")))
    }

    @Test fun theShortStubPutsADashedRingOnTheLastWorkedDay() {
        week()
        rule.onAllNodesWithTag("hole-worked", useUnmergedTree = true).assertCountEquals(1)
        rule.onAllNodesWithTag("hole-short", useUnmergedTree = true).assertCountEquals(1)
        rule.onAllNodesWithTag("hole-open", useUnmergedTree = true).assertCountEquals(5)
    }
}
