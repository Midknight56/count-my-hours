package com.midknightltd.countmyhours.data

import android.graphics.Bitmap
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.builtinNote
import com.midknightltd.countmyhours.ui.Seed
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.test.runTest
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/**
 * On a real phone (25 Nov) the phone model copied the schema text in the prompt back as its answer, twice, and the app
 * said it could not read the line. The two files under pixel/ are its real answers: that one, and the one it gave to a
 * prompt that shows one example answer.
 */
@RunWith(RobolectricTestRunner::class)
class ShiftDevicePromptTest {
    private val line = "started just after nine in the morning and left at half past five"
    private val date = "2026-11-25"
    private val zone = "America/New_York"
    private val echo = resource("f1_shift_schema_echo.txt")
    private val good = resource("f1_shift_example_answer.txt")
    private val schemaWords = listOf("\$schema", "additionalProperties", "\$defs", "\"required\"")

    @Before fun setUp() = TestShared.install()

    private fun resource(name: String) = javaClass.classLoader!!.getResource("pixel/$name")!!.readText()

    /** A phone with a model and no network. */
    private suspend fun phone(scope: CoroutineScope, vararg answers: FakeAnswer): DebugWorld {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true, online = false), online = false, answers = answers.toList())
        world.core.start()
        Seed.workspace(world.core)
        return world
    }

    /** As the real model did: a prompt that carries the schema gets the schema back. */
    private fun likeThePhone() = arrayOf(
        FakeAnswer(SHIFT_READER, match = "\"\$id\"", text = echo),
        FakeAnswer(SHIFT_READER, text = good),
    )

    @Test fun aSpokenShiftLineIsReadByThePhoneModel() = runTest {
        val read = phone(backgroundScope, *likeThePhone()).core.readShiftLine(line, date, zone)
        val shift = read.shifts.orEmpty().singleOrNull()
        assertEquals("device", read.source)
        assertTrue(shift.toString().contains("2026-11-25T09:00"), shift.toString())
        assertTrue(shift.toString().contains("2026-11-25T17:30"), shift.toString())
    }

    @Test fun theShiftPromptShowsAnExampleAndNoSchema() = runTest {
        val world = phone(backgroundScope, *likeThePhone())
        world.core.readShiftLine(line, date, zone)
        val call = world.engine.calls.single()
        schemaWords.forEach { assertFalse(call.prompt.contains(it), it) }
        assertTrue(call.prompt.contains("Line: $line"))
        assertTrue(call.prompt.contains("Example answer: {\"shifts\":"))
        assertTrue(call.prompt.contains("Wednesday $date"), call.prompt)
        assertEquals(256, call.spec.deviceAnswerTokens)
        assertEquals(0f, call.spec.temperature)
    }

    @Test fun aCopiedSchemaIsStillRefused() = runTest {
        val world = phone(backgroundScope, FakeAnswer(SHIFT_READER, text = echo))
        assertNull(world.core.readShiftLine(line, date, zone).shifts)
        assertEquals(2, world.engine.calls.size)
    }

    @Test fun theCloudKeepsItsOwnTemperatureAndThePhoneGetsZeroAgain() = runTest {
        val world = phone(backgroundScope, *likeThePhone())
        world.core.enableHoursCloud(SHIFT_READER)
        assertNull(world.core.router.feature(SHIFT_READER).temperature)
        world.core.readShiftLine(line, date, zone)
        assertEquals(0f, world.engine.calls.single().spec.temperature)
    }

    @Test fun theOtherPhoneReadsShowAShortShapeAndNoSchema() = runTest {
        val note = builtinNote().toString()
        val world = phone(backgroundScope,
            FakeAnswer(STUB_READER, text = "{}"), FakeAnswer(SCHEDULE_READER, text = "{}"),
            FakeAnswer(PAYROLL_NOTE, text = note))
        world.core.readStub("Gross 100.00")
        world.core.readSchedule("Sam", Bitmap.createBitmap(10, 10, Bitmap.Config.ARGB_8888))
        world.core.writePayrollNote("short")
        // The schedule has its own prompt with an example: ScheduleDevicePromptTest.
        for (id in listOf(STUB_READER, PAYROLL_NOTE)) {
            val prompt = world.engine.calls.first { it.spec.feature == id }.prompt
            schemaWords.forEach { assertFalse(prompt.contains(it), "$id $it") }
            assertTrue(prompt.contains("shaped like this:\n{\""), "$id: $prompt")
        }
    }

    /** A model that copies the shape back must not put its placeholder words in front of the person. */
    @Test fun aCopiedShapeIsNeverShownAsAnAnswer() = runTest {
        val stubShape = """{"period_start":{"value":"<date as written>","quote":"<exact words>"},"period_end":null,
            |"regular_hours":{"value":0,"quote":"<exact words>"},"overtime_hours":null,"rate":null,"gross":null}""".trimMargin()
        val dayShape = """{"days":[{"day":"<day as written>","start":"HH:MM","end":"HH:MM"}]}"""
        val body = "{{NAME}} {{EMPLOYER}} {{PERIOD}} {{HOURS_LOGGED}} {{HOURS_PAID}} {{GAP_HOURS}} {{GAP_MONEY}}"
        val world = phone(backgroundScope,
            FakeAnswer(STUB_READER, text = stubShape), FakeAnswer(SCHEDULE_READER, text = dayShape),
            FakeAnswer(PAYROLL_NOTE, text = """{"subject":"<subject line>","body":"$body"}"""))
        val stub = world.core.readStub(null, Bitmap.createBitmap(10, 10, Bitmap.Config.ARGB_8888))
        assertTrue(stub?.values.orEmpty().all { it.toString() == "null" }, stub.toString())
        assertTrue(world.core.readSchedule("Sam", Bitmap.createBitmap(10, 10, Bitmap.Config.ARGB_8888)).orEmpty().isEmpty())
        assertEquals(builtinNote(), world.core.writePayrollNote("short"))
    }
}
