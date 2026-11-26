package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import com.midknightltd.countmyhours.data.PAYROLL_NOTE
import com.midknightltd.countmyhours.data.stubRecords
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.hybridkit.fake.FakeAnswer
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

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w393dp-h851dp")
class PayrollNoteTimeoutTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    @Test fun timeoutShowsTheMessageAndTheNoteCanBeEdited() {
        val world = DebugWorld(
            scope,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true, online = false),
            online = false,
            today = PunchSeed.DAY,
            answers = listOf(FakeAnswer(PAYROLL_NOTE, error = "timeout", onSide = "ON_DEVICE")),
        )
        PunchSeed.story(world.core)
        val stub = world.core.stubRecords().first().word("id").orEmpty()
        rule.setContent { CountMyHoursApp(world.core, Screen.Note(stub)) }

        rule.onNodeWithText("Write").performClick()
        rule.onNodeWithText("This device could not read it. Try again or type it.").assertExists()
        rule.onNodeWithText("Edit").performScrollTo().performClick()
        rule.onNode(hasContentDescription("Subject") and hasSetTextAction()).performTextReplacement("Please check my pay")
        rule.onNode(hasContentDescription("Note") and hasSetTextAction()).performTextReplacement("I worked extra hours.")
        rule.onNodeWithText("Copy").assertIsEnabled()
    }
}
