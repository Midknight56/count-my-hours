package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.countmyhours.data.SHIFT_READER
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.formatDay
import com.midknightltd.countmyhours.logic.formatTime
import com.midknightltd.countmyhours.logic.rows
import com.midknightltd.countmyhours.logic.str
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlinx.coroutines.*
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class AddShiftScreenTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val modelLine = "Started at 9 am and finished at 5 pm"
    private val pickerMessage = "Could not read that line. Pick the times by hand."

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    private fun open(available: Boolean = true, answer: FakeAnswer? = null): DebugWorld {
        val world = DebugWorld(scope, device = FakeDeviceControl(
            if (available) DeviceStatus.AVAILABLE else DeviceStatus.UNAVAILABLE,
        ), world = FakeWorld(deviceAvailable = available, online = false), answers = listOfNotNull(answer),
            online = false, today = "2026-11-18")
        Seed.workspace(world.core)
        runBlocking { world.core.gate.refresh() }
        rule.setContent { CountMyHoursApp(world.core, Screen.AddShift) }
        return world
    }

    private fun read(line: String) {
        rule.onNodeWithContentDescription(S("s04.line")).performTextInput(line)
        rule.onNodeWithText(S("s04.read")).performScrollTo().performClick()
        rule.waitForIdle()
    }

    @Test fun stalledDeviceShowsPickerAndFocusesStart() {
        val world = open(answer = FakeAnswer(SHIFT_READER, text = """{"shifts":[]}""", delayMs = Long.MAX_VALUE))
        read(modelLine)
        assertEquals(1, world.engine.calls.size)
        rule.mainClock.advanceTimeBy(20_000)
        rule.onNodeWithText(pickerMessage).assertExists()
        rule.onNode(hasText(S("s04.start")) and hasClickAction()).assertIsFocused()
    }

    @Test fun emptyAnswerShowsPickerAndFocusesStart() {
        open(answer = FakeAnswer(SHIFT_READER, text = """{"shifts":[]}"""))
        read("Worked a long shift")
        rule.onNodeWithText(pickerMessage).assertExists()
        rule.onNode(hasText(S("s04.start")) and hasClickAction()).assertIsFocused()
    }

    @Test fun rulesFillDateTimesAndBreakWithoutCallingDevice() {
        val world = open(available = false)
        read("Worked Tuesday Nov 17 from 9 am to 5:30 pm, 30 min unpaid lunch")
        rule.onNodeWithText("Read by rules").assertExists()
        rule.onNodeWithText(formatDay("2026-11-17")).assertExists()
        rule.onNodeWithText(formatTime("T09:00")).assertExists()
        rule.onNodeWithText(formatTime("T17:30")).assertExists()
        rule.onNodeWithContentDescription(S("s04.break")).assertTextContains("30")
        assertTrue(world.engine.calls.isEmpty())
        val counts = runBlocking { world.core.ledger.counts(listOf(SHIFT_READER)).single() }
        assertEquals(0, counts.onDevice)
        assertEquals(0, counts.inCloud)
    }

    @Test fun judgeLineReadsOnDeviceOffline() {
        val line = TestShared.fixture("logic/shift_rules.json").rows("cases")
            .single { it.str("name") == "dated judge model line" }.str("line")
        val world = open(answer = FakeAnswer(SHIFT_READER, match = line, text = """
            {"shifts":[{"day_ref":"2026-11-02","start":"09:00","end":"17:30","break_min":0,
            "quotes":{"start":"09:00","end":"17:30"}}]}
        """.trimIndent()))
        read(line)
        rule.onNodeWithText(S("chip.device")).assertExists()
        rule.onNodeWithText("Read by rules").assertDoesNotExist()
        rule.onNodeWithText(formatDay("2026-11-02")).assertExists()
        assertEquals(Mode.ONLY_ON_DEVICE, world.engine.calls.single().spec.mode)
    }

    @Test fun rulesEventIsKeptInStrictMode() = checkRulesEvent(strict = true)
    @Test fun rulesEventIsKeptInReleaseMode() = checkRulesEvent(strict = false)

    private fun checkRulesEvent(strict: Boolean) {
        val telemetry = DebugWorld(scope, strictEvents = strict).core.telemetry
        val params = mapOf("source" to "rules", "rows" to 1, "result" to "success")
        assertTrue(telemetry.log("shift_read", params))
        assertEquals(params, telemetry.events.value.single().params)
    }
}
