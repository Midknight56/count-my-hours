package com.midknightltd.countmyhours.data

import android.graphics.Bitmap
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.preview.Decision
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import com.midknightltd.countmyhours.logic.*
import com.midknightltd.countmyhours.ui.Seed
import com.midknightltd.hybridkit.core.Mode
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class PrivateFieldsTest {
    @BeforeTest fun resources() { TestShared.install(); Shared.clear() }

    @Test fun syncStripsPrivateFieldsAndStubQuotes() = runTest {
        val w = DebugWorld(backgroundScope, signedIn = true)
        val core = w.core
        core.start()
        Seed.workspace(core)
        val row = TestShared.fixture("ai/f3_stubs.json").rows("cases").first()
        val settings = HoursSettings(1500, "USD", "biweekly", "2026-03-01", 1, OvertimeRule("none"), 0)
        val stub = assertNotNull(core.saveStub(checkStub(row.obj("answer"), row.str("text")), settings,
            "device", stubText = row.str("text"), stubPicture = "private image"))
        val key = "stubs/${stub.str("id")}"
        val fields = Shared.element("tables/device_only.json").jsonArray.map { it.jsonPrimitive.content }
        val local = core.workspace.value.domainRecords.getValue(key)
        assertEquals(row.str("text"), local.str("stub_text"))
        assertTrue(core.recordDomainChange(key, JsonObject(local + fields.associateWith { JsonPrimitive("private $it") })))
        core.syncNow()
        val base = "users/uid-test/workspaces/${core.workspace.value.record!!.id}"
        val synced = assertNotNull(w.account.read("$base/$key"))
        for (field in fields) assertFalse(field in synced, field)
        assertEquals(JsonObject(emptyMap()), synced["quotes"])
    }

    @Test fun privateReadersDoNotUseCloudAndPreviewIsBoundToTheCleanLine() = runTest {
        val w = DebugWorld(backgroundScope)
        w.core.start()
        Seed.workspace(w.core)
        assertEquals(Mode.ONLY_ON_DEVICE, w.core.router.feature("f2_schedule").mode)
        assertEquals(Mode.ONLY_ON_DEVICE, w.core.router.feature("f3_stub").mode)
        w.core.answerEligibility(true, "US")
        w.core.setCloudHelp(true)
        assertTrue(w.core.cloudOpen())
        assertNull(w.core.readStub("private stub"))
        assertNull(w.core.readSchedule("Private Name", byteArrayOf(1, 2, 3)))
        val private = mapOf("own_name" to "Nimble Thimble", "employer_name" to "Moss Kettle Works",
            "name_on_schedule" to "Thimble, N.", "stub_text" to "private stub", "schedule_text" to "private schedule")
        val line = "NIMBLE THIMBLE at Moss Kettle Works (Thimble, N.) worked 9 to 5"
        val today = "2026-03-09"
        val preview = assertNotNull(shiftCloudPreview(line, today, private))
        assertNull(shiftCloudBody(line, today, private, null))
        assertNull(shiftCloudBody("$line:30", today, private, preview))
        val body = assertNotNull(shiftCloudBody(line, today, private, preview))
        assertEquals("at  () worked 9 to 5", body.str("line"))
        for (value in private.values) assertFalse(body.toString().contains(value, ignoreCase = true))
        assertNull(shiftCloudPreview("private stub 9 to 5", today, private))
        assertNull(shiftCloudPreview("private schedule 9 to 5", today, private))
    }

    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    @Test fun shiftCloudRequestWaitsForYesAndUsesTheCleanLine() = runTest {
        val line = "Nimble Thimble at Moss Kettle Works worked 09:00 to 17:00"
        val clean = "at  worked 09:00 to 17:00"
        val answer = buildJsonObject {
            put("shifts", buildJsonArray { add(buildJsonObject {
                put("day_ref", "today")
                put("start", "09:00")
                put("end", "17:00")
                put("break_min", 0)
                put("quotes", buildJsonObject { put("start", "09:00"); put("end", "17:00") })
            }) })
        }
        val world = DebugWorld(backgroundScope, answers = listOf(FakeAnswer(SHIFT_READER, match = clean, obj = answer)))
        val core = world.core
        core.start()
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)
        val settings = HoursSettings(1500, "USD", "weekly", core.today(), 1, OvertimeRule("none"), 0)
        assertTrue(core.createHoursWorkspace("My work", settings, "Nimble Thimble", "Moss Kettle Works"))

        val refused = async { core.readShiftLine(line, core.today(), "America/New_York") }
        runCurrent()
        val first = assertNotNull(core.sheetFlow.value)
        assertEquals(clean, first.payload.text)
        assertTrue(world.engine.calls.isEmpty())
        first.answer.complete(Decision.NOT_NOW)
        assertNull(refused.await().shifts)
        assertTrue(world.engine.calls.isEmpty())

        val approved = async { core.readShiftLine(line, core.today(), "America/New_York") }
        runCurrent()
        val second = assertNotNull(core.sheetFlow.value)
        assertEquals(clean, second.payload.text)
        assertTrue(world.engine.calls.isEmpty())
        second.answer.complete(Decision.SEND)
        assertEquals(1, approved.await().shifts?.size)
        val call = world.engine.calls.single()
        assertEquals(Mode.ONLY_IN_CLOUD, call.spec.mode)
        assertTrue(call.prompt.contains(clean))
        assertFalse(call.prompt.contains("Nimble Thimble"))
        assertFalse(call.prompt.contains("Moss Kettle Works"))
    }

    @Test fun scheduleAndStubPhotosStayOnTheDeviceWithCloudOpen() = runTest {
        val schedule = TestShared.fixture("ai/f2_good.json")
        val stub = TestShared.fixture("ai/f3_stubs.json").rows("cases").first()
        val world = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true),
            answers = listOf(FakeAnswer(SCHEDULE_READER, obj = schedule.obj("answer")), FakeAnswer(STUB_READER, obj = stub.obj("answer"))))
        val core = world.core
        core.start()
        Seed.workspace(core)
        core.answerEligibility(true, "US")
        core.setCloudHelp(true)
        assertTrue(core.cloudOpen())
        val photo = Bitmap.createBitmap(16, 16, Bitmap.Config.ARGB_8888)
        try {
            assertEquals(schedule.rows("expected"), core.readSchedule("Private Name", photo))
            assertNotNull(core.readStub(image = photo))
        } finally {
            photo.recycle()
        }
        assertEquals(listOf(SCHEDULE_READER, STUB_READER), world.engine.calls.map { it.spec.feature })
        assertTrue(world.engine.calls.all { it.hadImage && it.spec.mode == Mode.ONLY_ON_DEVICE })
        assertNull(core.sheetFlow.value)
    }
}
