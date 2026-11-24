package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.unit.dp
import com.midknightltd.countmyhours.data.stubRecords
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.word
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

/**
 * Section labels read as the board draws them: bold, in sentence case. They were small capitals ("WEEK BY WEEK").
 */
@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w393dp-h851dp")
class LabelCaseTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    @Test fun theVerdictLabelIsInSentenceCase() {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE), world = FakeWorld(deviceAvailable = false, online = false),
            online = false, today = PunchSeed.DAY)
        PunchSeed.story(world.core)
        val stub = world.core.stubRecords().first().word("id").orEmpty()
        rule.setContent { CountMyHoursApp(world.core, Screen.Verdict(stub)) }
        rule.waitForIdle()
        rule.onNodeWithText("Week by week").assertExists()
        rule.onAllNodesWithText("WEEK BY WEEK").assertCountEquals(0)
    }

    @Test fun theNoteTextHasRoomInsideItsBox() {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.UNAVAILABLE), world = FakeWorld(deviceAvailable = false, online = false),
            online = false, today = PunchSeed.DAY)
        PunchSeed.story(world.core)
        val stub = world.core.stubRecords().first().word("id").orEmpty()
        rule.setContent { CountMyHoursApp(world.core, Screen.Note(stub)) }
        rule.waitForIdle()
        rule.onNodeWithText(S("s10.write")).performClick()
        rule.waitForIdle()
        val label = rule.onNodeWithText(S("s10.body")).fetchSemanticsNode().boundsInRoot.bottom
        val text = rule.onNode(hasText("Hello", substring = true)).fetchSemanticsNode().boundsInRoot.top
        val room = with(rule.density) { 18.dp.toPx() }
        kotlin.test.assertTrue(text - label >= room, "the note text starts ${text - label} px under its label, wanted at least $room")
    }
}
