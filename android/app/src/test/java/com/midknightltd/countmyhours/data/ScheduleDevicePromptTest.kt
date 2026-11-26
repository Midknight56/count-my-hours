package com.midknightltd.countmyhours.data

import android.graphics.Bitmap
import com.midknightltd.countmyhours.debug.DebugWorld
import com.midknightltd.countmyhours.debug.FakeDeviceControl
import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.checkSchedule
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.countmyhours.ui.Seed
import com.midknightltd.countmyhours.ui.scheduleFields
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/**
 * On a real phone (25 Nov) the schedule picture with two days for Alex came back with the first day only, from a prompt
 * with no example. The file under pixel/ is that real answer. The two day answer is the shared case's.
 */
@RunWith(RobolectricTestRunner::class)
class ScheduleDevicePromptTest {
    private val oneDay = javaClass.classLoader!!.getResource("pixel/f2_schedule_one_day.txt")!!.readText()

    @Before fun setUp() = TestShared.install()

    private val table get() = TestShared.fixture("logic/schedule_dates.json").getValue("table").jsonObject
    private val picture get() = Bitmap.createBitmap(10, 10, Bitmap.Config.ARGB_8888)

    /** A phone with a model and no network. */
    private suspend fun phone(scope: CoroutineScope, vararg answers: FakeAnswer): DebugWorld {
        val world = DebugWorld(scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(deviceAvailable = true, online = false), online = false, answers = answers.toList())
        world.core.start()
        Seed.workspace(world.core)
        return world
    }

    /** As the real model did without an example; with one that shows two days, both. */
    private fun likeThePhone() = arrayOf(
        FakeAnswer(SCHEDULE_READER, match = "Example schedule:", text = table.getValue("answer").toString()),
        FakeAnswer(SCHEDULE_READER, text = oneDay),
    )

    @Test fun bothDaysOfTheRealScheduleComeBackWithTheirDates() = runTest {
        val rows = phone(backgroundScope, *likeThePhone()).core.readSchedule("Alex", picture).orEmpty()
        assertEquals(listOf("2026-11-30", "2026-12-01"), rows.map { scheduleFields(it, "2026-11-25").date })
    }

    @Test fun thePromptShowsOneExampleOfTwoDaysAndNoSchema() = runTest {
        val world = phone(backgroundScope, *likeThePhone())
        world.core.readSchedule("Alex", picture)
        val call = world.engine.calls.single()
        for (word in listOf("\$schema", "additionalProperties", "\$defs", "\"required\"", "HH:MM"))
            assertFalse(call.prompt.contains(word), word)
        val example = call.prompt.substringAfter("Example answer: ").substringBefore("\n")
        val parsed = Json.parseToJsonElement(example).jsonObject
        assertTrue(world.core.guard.check(featureSchema(SCHEDULE_READER), parsed).ok, example)
        assertEquals(2, checkSchedule(parsed, copied = true).size)
        assertTrue(call.prompt.contains("Copy each start and end exactly as written"), call.prompt)
        assertTrue(call.prompt.indexOf("Example schedule:") < call.prompt.indexOf("Name as written: Alex"), call.prompt)
        assertTrue(call.prompt.contains("the weekday and the date written at the top of that column"), call.prompt)
        assertTrue(call.hadImage)
        assertEquals(512, call.spec.deviceAnswerTokens)
        assertEquals(0f, call.spec.temperature)
    }

    /** The example's days are not this person's: a model that hands them back has read nothing. */
    @Test fun theCopiedExampleIsNotShownAsASchedule() = runTest {
        val first = phone(backgroundScope, *likeThePhone())
        first.core.readSchedule("Alex", picture)
        val example = first.engine.calls.single().prompt.substringAfter("Example answer: ").substringBefore("\n")
        val world = phone(backgroundScope, FakeAnswer(SCHEDULE_READER, text = example))
        assertTrue(world.core.readSchedule("Alex", picture).orEmpty().isEmpty())
    }

    /** One day of the example's, among real ones, is a real schedule that happens to match. */
    @Test fun aRealRowThatMatchesOneExampleRowIsKept() = runTest {
        val first = phone(backgroundScope, *likeThePhone())
        first.core.readSchedule("Alex", picture)
        val example = first.engine.calls.single().prompt.substringAfter("Example answer: ").substringBefore("\n")
        val one = example.substringBefore("},") + "},{\"day\":\"Mon 11/30\",\"start\":\"09:00\",\"end\":\"17:00\"}]}"
        val world = phone(backgroundScope, FakeAnswer(SCHEDULE_READER, text = one))
        assertEquals(2, world.core.readSchedule("Alex", picture).orEmpty().size)
    }

    @Test fun thePhoneReadsRecordedClockFormatsAndKeepsUnclearDays() = runTest {
        for ((index, row) in TestShared.cases(TestShared.fixture("logic/schedule_clock.json"), "cases").withIndex()) {
            val world = phone(backgroundScope, FakeAnswer(SCHEDULE_READER, text = row.getValue("answer").toString()))
            val read = world.core.readSchedule("Jo", picture)
            assertEquals(row.getValue("expected").jsonArray.map { it.jsonObject }, read)
            if (index == 0) {
                val shift = scheduleFields(read!!.first(), "2026-10-12").proposal()!!
                assertEquals("2026-10-13T06:00", shift.word("end")?.take(16))
            }
        }
    }

    @Test fun thePhoneChecksProposedTimesAgainstTheWrittenTimes() = runTest {
        for (row in TestShared.cases(TestShared.fixture("logic/schedule_proposals.json"), "cases")) {
            val world = phone(backgroundScope, FakeAnswer(SCHEDULE_READER, text = row.getValue("answer").toString()))
            val before = world.core.shiftRecords()
            val read = world.core.readSchedule("Jo", picture)
            assertEquals(row.getValue("expected").jsonArray.map { it.jsonObject }, read, row.word("name"))
            assertEquals(before, world.core.shiftRecords())
        }
    }
}
