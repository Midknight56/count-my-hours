package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.countmyhours.data.MODEL_TEST
import com.midknightltd.countmyhours.data.PAYROLL_NOTE
import com.midknightltd.countmyhours.data.writePayrollNote
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlin.test.assertEquals
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

// A phone model answered "1. **Circle**" on the model screen's Try it, and the screen showed the asterisks (Pixel,
// 25 Nov 2026). A model's own words are shown as plain text, on Try it and in a payroll note.
@RunWith(RobolectricTestRunner::class)
class PlainAnswerShownTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun tryItShowsTheAnswerWithoutMarkdownMarks() {
        val world = DebugWorld(
            scope,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(feature = MODEL_TEST, text = "1. **Circle**\n2. *Square*")),
        )
        rule.setContent { ScreensModel(world.core, onBack = {}) }
        rule.waitUntil(5_000) { rule.onAllNodesWithText("Try it").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithText("Try it").performScrollTo().performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("try-answer").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("try-answer").assertTextEquals("1. Circle\n2. Square")
    }

    @Test fun aPayrollNoteFromTheModelHasNoMarkdownMarks() = runTest {
        val answer = """{"subject":"## Hours for **{{PERIOD}}**",""" +
            """"body":"Hello **{{EMPLOYER}}**,\n\n- I logged {{HOURS_LOGGED}} and was paid {{HOURS_PAID}}.\n""" +
            """- The gap is *{{GAP_HOURS}}* ({{GAP_MONEY}}).\n\nThank you,\n`{{NAME}}`"}"""
        val world = DebugWorld(
            backgroundScope,
            device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true, online = false),
            online = false,
            answers = listOf(FakeAnswer(PAYROLL_NOTE, onSide = "ON_DEVICE", text = answer)),
        )
        world.core.start()
        val note = world.core.writePayrollNote("short")
        assertEquals("Hours for {{PERIOD}}", note.word("subject"))
        assertEquals("Hello {{EMPLOYER}},\n\n• I logged {{HOURS_LOGGED}} and was paid {{HOURS_PAID}}.\n" +
            "• The gap is {{GAP_HOURS}} ({{GAP_MONEY}}).\n\nThank you,\n{{NAME}}", note.word("body"))
    }
}
