package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.TestShared
import com.midknightltd.countmyhours.logic.checkSchedule
import com.midknightltd.countmyhours.logic.checkShiftLine
import com.midknightltd.countmyhours.logic.checkStub
import com.midknightltd.countmyhours.logic.word
import com.midknightltd.hybridkit.guard.DirSchemaSource
import com.midknightltd.hybridkit.guard.SchemaGuard
import kotlinx.serialization.json.*
import java.io.File
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.junit.runners.Parameterized
import kotlin.test.assertEquals
import kotlin.test.assertNull

class DeviceReadSweepTest {
    @Before fun setUp() = TestShared.install()

    private val cases get() = TestShared.cases(TestShared.fixture("ai/device-read-sweep.json"), "cases")
    private fun case(id: String) = cases.single { it.word("id") == id }
    private val guard = SchemaGuard(DirSchemaSource(File(TestShared.dir, "schemas")))
    private fun feature(row: JsonObject) = when (row.word("read")) {
        "shift" -> SHIFT_READER
        "schedule" -> SCHEDULE_READER
        else -> STUB_READER
    }

    internal fun replay(row: JsonObject, attempt: Int = 0, device: Boolean = true): HoursShape? {
        val id = feature(row)
        val raw = row.getValue("raw").jsonArray[attempt].jsonPrimitive.content
        return guard.checkedHoursShape(featureSchema(id), raw, device && id in hoursDeviceRepair, hoursDeviceRepair[id])
    }

    internal fun checked(row: JsonObject, answer: JsonObject): JsonElement {
        val args = row.getValue("args").jsonObject
        return when (feature(row)) {
            SHIFT_READER -> {
                val shifts = checkShiftLine(args.word("line")!!, answer, args.word("date")!!, args.word("zone")!!)
                shifts?.let { JsonArray(it.map { shift -> buildJsonArray {
                    add(shift.word("date")!!)
                    add(shift.word("start")!!.take(16))
                    add(shift.word("end")!!.take(16))
                    add(shift.getValue("unpaid_break_min"))
                } }) } ?: JsonNull
            }
            SCHEDULE_READER -> JsonArray(checkSchedule(answer, device = true).map { shift ->
                JsonArray(listOf("day", "start", "end").map(shift::getValue))
            })
            else -> JsonArray(checkStub(answer, args.word("text"), device = true).values.map {
                (it as? JsonObject)?.getValue("value") ?: JsonNull
            })
        }
    }

    internal fun proposals(row: JsonObject, attempt: Int): JsonElement =
        replay(row, attempt)?.let { checked(row, it.data) }
            ?: if (feature(row) == SCHEDULE_READER) JsonArray(emptyList()) else JsonNull

    @Test fun recordedPhoneReplies() {
        val mismatches = cases.flatMap { row ->
            val attempts = if (feature(row) == SCHEDULE_READER) 0..0 else 0..1
            attempts.mapNotNull { attempt ->
                val actual = proposals(row, attempt)
                val expected = row.getValue("expected")
                if (expected == actual) null else "${row.word("id")} reply ${attempt + 1}: expected $expected, got $actual"
            }
        }
        assertEquals(emptyList(), mismatches)
    }

    @Test fun oldScheduleRetryAlreadyReadsCompactTimes() {
        val row = case("cmh-schedule-06")
        assertEquals(row.getValue("expected"), replay(row, attempt = 1)?.let { checked(row, it.data) })
    }

    @Test fun sameBadShapesStillFailInCloud() {
        for (id in listOf("cmh-stub-03", "cmh-stubphoto-01", "cmh-schedule-06", "cmh-shift-07")) {
            assertNull(replay(case(id), device = false), id)
        }
    }

    @Test fun identifiesScheduleRowsLeftOut() {
        val result = replay(case("cmh-schedule-06"))!!
        val dropped = result.leftOut.single()
        assertEquals("/days/1", dropped.path)
        assertEquals("13 Oct", dropped.raw.jsonObject.word("day"))
    }

    @Test fun stubNeedsMatchingUnitsAndClearDates() {
        val raw = """
            {"period_start":{"value":"1/10/2026","quote":"Pay period 1/10/2026"},
            "period_end":{"value":"14/10/2026","quote":"14/10/2026"},
            "regular_hours":{"value":"3 hrs","quote":"Regular 3 hrs"},
            "overtime_hours":{"value":"15 minutes","quote":"OT 15 minutes"},
            "rate":{"value":"$18.50/hr","quote":"Rate $18.50/hr"},
            "gross":{"value":"$50-70","quote":"Gross $50-70"},"unknown":"drop this key"}
        """.trimIndent()
        val source = "Pay period 1/10/2026 (October 1, 2026) to 14/10/2026\nRegular 3 hrs\nOT 15 minutes\nRate $18.50/hr\nGross $50-70"
        val result = guard.checkedHoursShape(featureSchema(STUB_READER), raw, true, hoursDeviceRepair[STUB_READER])!!
        val stub = checkStub(result.data, source, device = true)
        assertEquals(listOf("2026-10-01", "2026-10-14", "180", null, "1850", null),
            stub.values.map { (it as? JsonObject)?.word("value") })
        assertEquals(listOf("/overtime_hours", "/gross", "/unknown"), result.leftOut.map { it.path })
    }

    @Test fun missingStubFieldsAreBlankOnlyOnDevice() {
        val schema = featureSchema(STUB_READER)
        val raw = """{"gross":{"value":"$740.00","quote":"Total earnings $740.00"}}"""
        val result = guard.checkedHoursShape(schema, raw, true, hoursDeviceRepair[STUB_READER])!!
        assertEquals(5, result.leftOut.size)
        assertEquals("74000", checkStub(result.data, device = true)["gross_cents"]?.jsonObject?.word("value"))
        assertNull(guard.checkedHoursShape(schema, raw))
    }
}

@RunWith(Parameterized::class)
class PhoneRecountTest(@Suppress("UNUSED_PARAMETER") id: String, private val row: JsonObject) {
    @Test fun replaysPhoneAnswer() {
        TestShared.install()
        val sweep = DeviceReadSweepTest()
        for (attempt in row.getValue("raw").jsonArray.indices) {
            val actual = sweep.proposals(row, attempt)
            assertEquals(row.getValue("expected"), actual, "reply ${attempt + 1}")
        }
    }

    companion object {
        @JvmStatic
        @Parameterized.Parameters(name = "{0}")
        fun cases() = TestShared.cases(TestShared.fixture("ai/phone-recount.json"), "cases")
            .map { arrayOf(it.word("id"), it) }
    }
}
