package com.midknightltd.countmyhours.ui

import android.graphics.Bitmap
import com.midknightltd.countmyhours.data.Core
import com.midknightltd.countmyhours.data.PAYROLL_NOTE
import com.midknightltd.countmyhours.data.SCHEDULE_READER
import com.midknightltd.countmyhours.data.SHIFT_READER
import com.midknightltd.countmyhours.data.STUB_READER
import com.midknightltd.countmyhours.data.readScheduleWithSource
import com.midknightltd.countmyhours.data.readShiftLine
import com.midknightltd.countmyhours.data.readStubWithSource
import com.midknightltd.countmyhours.data.writePayrollNoteWithSource
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.shape
import com.midknightltd.countmyhours.logic.stubFields
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
class PhoneBankReplayTest {
    @Before fun install() = TestShared.install()

    @Test fun shifts() = runTest { replay("shift", SHIFT_READER, backgroundScope) }
    @Test fun pastedStubs() = runTest { replay("stub", STUB_READER, backgroundScope) }
    @Test fun stubPhotos() = runTest { replay("stubphoto", STUB_READER, backgroundScope) }
    @Test fun schedules() = runTest { replay("schedule", SCHEDULE_READER, backgroundScope) }
    @Test fun payrollNotes() = runTest { replay("paynote", PAYROLL_NOTE, backgroundScope) }

    private suspend fun replay(read: String, feature: String, scope: CoroutineScope) {
        val bank = TestShared.fixture("phone-bank/$read.json")
        val answers = bank.getValue("answers").jsonObject
        for (row in TestShared.cases(bank, "cases")) {
            val id = row.getValue("id").jsonPrimitive.content
            val input = row.getValue("input").jsonObject
            val sequence = row.getValue("replies").jsonArray.map { it.jsonPrimitive.int }
            val catalog = answers.getValue(id).jsonArray
            val replies = sequence.map { FakeAnswer(feature, text = catalog[it].jsonPrimitive.content, times = 1) }
            val label = "$id $sequence"
            val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
                world = FakeWorld(deviceAvailable = true, online = false), online = false,
                answers = replies + FakeAnswer(feature, error = "bad_output"),
                today = input.word("date") ?: "2026-11-26")
            val core = world.core
            Seed.workspace(core, "Sweep")
            core.start()

            val image = if ("picture" in input) Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888) else null
            try {
                assertEquals(row.getValue("expect"), readOutput(core, read, input, image), label)
            } finally {
                image?.recycle()
            }
            val calls = world.engine.calls
            assertTrue(calls.all { it.spec.feature == feature && it.spec.mode == Mode.ONLY_ON_DEVICE }, label)
            assertTrue(calls.all { it.hadImage == (image != null) }, label)
            if (replies.isEmpty()) assertEquals(0, calls.size, label)
            else assertTrue(calls.size in 1..(replies.size + 1), label)
        }
    }

    private suspend fun readOutput(core: Core, read: String, input: JsonObject, image: Bitmap?): JsonElement {
        fun arg(key: String) = input.getValue(key).jsonPrimitive.content
        return when (read) {
            "shift" -> core.readShiftLine(arg("line"), arg("date"), arg("zone")).shifts?.let(::JsonArray) ?: JsonNull
            "stub", "stubphoto" -> core.readStubWithSource(input.word("text"), image)?.value?.let { fields ->
                buildJsonObject {
                    for ((shownKey, storedKey) in stubFields) fields.shape(storedKey)?.let { put(shownKey, it) }
                }
            } ?: JsonNull
            "schedule" -> JsonArray(core.readScheduleWithSource(arg("name"), requireNotNull(image))?.value.orEmpty().map { row ->
                val fields = scheduleFields(row, core.today())
                buildJsonObject {
                    put("date", fields.date)
                    put("start", fields.start)
                    put("end", fields.end)
                    if (fields.start.isEmpty() || fields.end.isEmpty()) {
                        put("hint", S("s06.enter_times", "day" to displayWords(row.word("day").orEmpty())))
                    } else if (fields.date.isEmpty()) {
                        put("hint", S("common.real_date"))
                    }
                }
            })
            "paynote" -> core.writePayrollNoteWithSource(arg("kind")).value
            else -> error("Unknown phone read $read")
        }
    }
}
