package com.midknightltd.countmyhours.ui

import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.builtinNote
import com.midknightltd.countmyhours.logic.readShiftByRules
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.gate.GateState
import kotlinx.coroutines.*
import org.junit.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertTrue
import kotlin.test.assertNull

@RunWith(RobolectricTestRunner::class)
class ReadModelGateTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun install() = TestShared.install()
    @After fun close() = scope.cancel()

    private val shiftLine = "2026-11-02: Started at 09:00 and finished at 17:30"

    private fun open(
        cloud: Boolean = false,
        device: FakeDeviceControl = FakeDeviceControl(DeviceStatus.DOWNLOADABLE),
        screen: (DebugWorld) -> Screen,
    ): DebugWorld {
        val world = DebugWorld(scope, device = device,
            world = FakeWorld(deviceAvailable = false, online = cloud), online = cloud, today = PunchSeed.DAY)
        runBlocking { world.core.start() }
        PunchSeed.story(world.core)
        if (cloud) {
            world.core.answerEligibility(true, "US")
            world.core.setCloudHelp(true)
            assertTrue(world.core.cloudOpen())
        }
        rule.setContent { CountMyHoursApp(world.core, screen(world)) }
        return world
    }

    private fun downloadAndType(world: DebugWorld) {
        rule.onNodeWithText(S("gate.downloadable")).assertExists()
        rule.onNodeWithText(S("gate.get")).assertExists()
        rule.onNodeWithText(S("gate.type_it")).assertExists()
        rule.onNodeWithText(S("gate.use_cloud")).assertDoesNotExist()
        assertTrue(world.core.gate.state.value is GateState.CanDownload)
        assertTrue(world.engine.calls.isEmpty())
    }

    @Test fun shiftLineKeepsThePickers() {
        val world = open { Screen.AddShift }
        rule.onNodeWithContentDescription(S("s04.line")).performTextInput(shiftLine)
        rule.onNodeWithText(S("s04.read")).assertIsEnabled().performScrollTo().performClick()
        rule.onNodeWithText(S("s04.could_not_read")).assertDoesNotExist()
        downloadAndType(world)
    }

    @Test fun pasteStubOffersHandEntry() {
        val world = open { Screen.StubCheck }
        rule.onNodeWithText(S("s08.paste")).performClick()
        rule.onNodeWithContentDescription(S("s08.paste_label")).assertDoesNotExist()
        rule.onNodeWithText(S("s08.type")).assertIsEnabled()
        downloadAndType(world)
    }

    @Test fun stubPhotoOffersHandEntry() {
        val world = open { Screen.StubCheck }
        rule.onNodeWithText(S("s08.photo")).performClick()
        rule.onNodeWithText(S("s06.camera")).assertDoesNotExist()
        rule.onNodeWithText(S("s08.type")).assertIsEnabled()
        downloadAndType(world)
    }

    @Test fun schedulePhotoOffersHandEntry() {
        open { Screen.Schedule }
        rule.onNodeWithText(S("s06.camera")).assertDoesNotExist()
        rule.onNodeWithText(S("s06.no_model")).assertExists()
        rule.onNodeWithText(S("s06.type")).assertIsEnabled()
        rule.onNodeWithText(S("s06.missed")).assertDoesNotExist()
        rule.onNodeWithText(S("gate.get")).assertDoesNotExist()
    }

    @Test fun getTheModelStartsFromTheTap() {
        val world = open { Screen.AddShift }
        downloadAndType(world)
        rule.onNodeWithText(S("gate.get")).performScrollTo().performClick()
        rule.waitUntil {
            rule.waitForIdle()
            world.core.gate.state.value is GateState.Ready
        }
        rule.onNodeWithText(S("gate.get")).assertDoesNotExist()
    }

    @Test fun payrollNoteOffersHandEntry() {
        val world = open { Screen.Note(it.core.stubRecords().first().word("id")!!) }
        downloadAndType(world)
        rule.onNodeWithText(S("s10.write")).assertIsEnabled().performScrollTo().performClick()
        rule.onNodeWithText(S("s10.device_timeout")).assertDoesNotExist()
        rule.onNodeWithText("Hours for Nov 2 to Nov 15").assertExists()
        rule.onNodeWithText(S("gate.type_it")).performScrollTo().performClick()
        rule.onNode(hasContentDescription(S("s10.body")) and hasSetTextAction()).assertExists()
    }

    private fun approveCloudRead(world: DebugWorld, approvalTimeoutMillis: Long = 5000) {
        rule.waitUntil(approvalTimeoutMillis) {
            rule.waitForIdle()
            rule.onAllNodesWithTag("up-sheet").fetchSemanticsNodes().isNotEmpty()
        }
        rule.onNodeWithTag("model-missing").assertDoesNotExist()
        assertTrue(world.engine.calls.isEmpty())
        rule.onNodeWithTag("up-send").performScrollTo().performClick()
        rule.waitUntil(5000) {
            rule.waitForIdle()
            rule.onAllNodesWithText("In the cloud").fetchSemanticsNodes().isNotEmpty()
        }
    }

    @Test fun shiftReadAsksBeforeUsingTheCloud() {
        assertNull(readShiftByRules(shiftLine, PunchSeed.DAY, "UTC"))
        val world = open(cloud = true) { Screen.AddShift }
        world.engine.script(FakeAnswer(SHIFT_READER, match = shiftLine, obj = walkShift("2026-11-02", "17:30")))
        rule.onNodeWithContentDescription(S("s04.line")).performTextInput(shiftLine)
        rule.onNodeWithText(S("s04.read")).assertIsEnabled().performScrollTo().performClick()
        approveCloudRead(world)
    }

    @Test fun aFailedShiftCheckOffersTypingWithoutBlamingTheLine() {
        val device = FakeDeviceControl(beforeStatus = { error("status failed") })
        open(device = device) { Screen.AddShift }
        rule.onNodeWithContentDescription(S("s04.line")).performTextInput(shiftLine)
        rule.onNodeWithText(S("s04.read")).assertIsEnabled().performScrollTo().performClick()
        rule.onNodeWithText("Could not check the on device model. Try again.").assertExists()
        rule.onNodeWithText(S("gate.type_it")).assertIsEnabled()
        rule.onNodeWithText(S("s04.could_not_read")).assertDoesNotExist()
    }

    @Test fun aTimedOutShiftCheckKeepsNormalCloudApproval() {
        var timeOut = false
        val device = FakeDeviceControl(beforeStatus = { if (timeOut) awaitCancellation() else error("status failed") })
        val world = open(cloud = true, device = device) { Screen.AddShift }
        world.engine.script(FakeAnswer(SHIFT_READER, match = shiftLine, obj = walkShift("2026-11-02", "17:30")))
        rule.onNodeWithContentDescription(S("s04.line")).performTextInput(shiftLine)
        rule.runOnIdle { timeOut = true }
        rule.onNodeWithText(S("s04.read")).assertIsEnabled().performScrollTo().performClick()
        approveCloudRead(world, approvalTimeoutMillis = 10_000)
        assertTrue(world.core.gate.state.value == GateState.CheckFailed(timedOut = true))
    }

    @Test fun aFailedScheduleCheckKeepsTypingAvailable() {
        val device = FakeDeviceControl(beforeStatus = { error("status failed") })
        open(device = device) { Screen.Schedule }
        rule.onNodeWithText("Could not check the on device model. Try again.").assertExists()
        rule.onNodeWithText(S("s06.type")).assertIsEnabled()
        rule.onNodeWithText(S("s06.camera")).assertDoesNotExist()
        rule.onNodeWithText(S("s06.missed")).assertDoesNotExist()
    }

    @Test fun writeAsksBeforeUsingTheCloud() {
        val world = open(cloud = true) { Screen.Note(it.core.stubRecords().first().word("id")!!) }
        world.engine.script(FakeAnswer(PAYROLL_NOTE, obj = builtinNote()))
        rule.onNodeWithText(S("s10.write")).assertIsEnabled().performScrollTo().performClick()
        approveCloudRead(world)
    }
}
