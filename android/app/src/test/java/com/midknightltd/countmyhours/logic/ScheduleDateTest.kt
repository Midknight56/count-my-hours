package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

/** The same cases as the web's scheduleDate test: shared/fixtures/logic/schedule_dates.json. */
@RunWith(RobolectricTestRunner::class)
class ScheduleDateTest {
    @Before fun setUp() = TestShared.install()

    private fun JsonObject.text(key: String) = getValue(key).jsonPrimitive.content

    @Test fun aScheduleColumnBecomesADate() {
        for (row in TestShared.fixture("logic/schedule_dates.json").getValue("cases").jsonArray.map { it.jsonObject }) {
            assertEquals(row.text("date"), scheduleDate(row.text("day"), row.text("today")).orEmpty(), row.text("name"))
        }
    }

    @Test fun bothDaysOfTheRealScheduleGetADate() {
        val table = TestShared.fixture("logic/schedule_dates.json").getValue("table").jsonObject
        val dates = checkSchedule(table.getValue("answer").jsonObject)
            .map { scheduleDate(it.getValue("day").jsonPrimitive.content, table.text("today")).orEmpty() }
        assertEquals(table.getValue("dates").jsonArray.map { it.jsonPrimitive.content }, dates)
    }
}
