package com.midknightltd.countmyhours.ui

import com.midknightltd.countmyhours.data.*
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.preview.Decision
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

internal fun walkWorld(scope: CoroutineScope, online: Boolean) = DebugWorld(
    scope, online = online, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
    world = FakeWorld(deviceAvailable = true), today = "2026-11-02",
)

internal fun walkShift(day: String, end: String) = buildJsonObject {
    putJsonArray("shifts") {
        addJsonObject {
            put("day_ref", day)
            put("start", "09:00")
            put("end", end)
            put("break_min", 0)
            putJsonObject("quotes") {
                put("start", "09:00")
                put("end", end)
            }
        }
    }
}

@RunWith(RobolectricTestRunner::class)
@OptIn(ExperimentalCoroutinesApi::class)
class JudgeWalkBadTest {
    @Before fun install() = TestShared.install()

    @Test fun lineWithoutTimeIsRefused() = runTest {
        val world = walkWorld(backgroundScope, false)
        val core = world.core
        core.start()
        Seed.workspace(core)
        val line = "Worked a long shift"
        world.engine.script(FakeAnswer(SHIFT_READER, match = line, obj = walkShift("today", "17:00")))
        val result = core.readShiftLine(line, core.today(), "UTC")
        assertTrue(result.refused, "The unsupported times must be refused.")
        assertNull(result.shifts)
        assertTrue(core.shiftRecords().isEmpty())
    }

    @Test fun missingGrossStaysBlank() = runTest {
        val world = walkWorld(backgroundScope, false)
        world.core.start()
        Seed.workspace(world.core)
        val full = TestShared.fixture("ai/f3_stubs.json").rows("cases").first()
        val text = full.str("text").substringBefore("\nGross pay")
        world.engine.script(FakeAnswer(STUB_READER, match = text, obj = full.obj("answer")))
        val checked = assertNotNull(world.core.readStub(text))
        assertEquals(1920, checked.obj("regular_minutes")["value"]?.jsonPrimitive?.int)
        assertEquals(JsonNull, checked["gross_cents"])
    }

    @Test fun offlineWithoutApprovalKeepsTheRecordAndQueuesNothing() = runTest {
        val world = walkWorld(backgroundScope, true)
        val core = world.core
        core.start()
        Seed.workspace(core)
        val date = core.today()
        val shift = buildJsonObject {
            put("date", date)
            put("start", "${date}T09:00:00Z")
            put("end", "${date}T17:00:00Z")
            put("unpaid_break_min", 0)
        }
        assertNotNull(core.saveShift(shift, "picker"))
        val before = core.shiftRecords().map { it.shift }
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)
        val sample = TestShared.fixture("ai/f4_good.json")
        val reading = async { core.queueRulePage(sample.str("text"), "Example source") }
        runCurrent()
        val sheet = assertNotNull(core.sheetFlow.value)
        world.setOnline(false)
        sheet.answer.complete(Decision.NOT_NOW)
        reading.await()
        assertTrue(core.env.jobStore.all().isEmpty(), "Nothing should be queued without approval.")
        assertTrue(world.engine.calls.isEmpty())
        assertEquals(before, core.shiftRecords().map { it.shift })
    }

    @Test fun notNowSendsNothingAndQueuesNothing() = runTest {
        val world = walkWorld(backgroundScope, true)
        val core = world.core
        core.start()
        Seed.workspace(core)
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)
        val sample = TestShared.fixture("ai/f4_good.json")
        world.engine.script(FakeAnswer(RULE_READER, obj = sample.obj("answer")))
        val reading = async { core.queueRulePage(sample.str("text"), "Example source") }
        runCurrent()
        val sheet = assertNotNull(core.sheetFlow.value)
        assertTrue(world.engine.calls.isEmpty())
        sheet.answer.complete(Decision.NOT_NOW)
        reading.await()
        runCurrent()
        assertTrue(world.engine.calls.isEmpty(), "Not now should never send the page.")
        assertTrue(core.env.jobStore.all().isEmpty())
    }
}
