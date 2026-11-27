package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

/** The same cases as the web's: shared/fixtures/logic/line_date_cases.json. */
@RunWith(RobolectricTestRunner::class)
class LineDateTest {
    @Before fun setUp() = TestShared.install()

    @Test fun theDateATypedShiftLineNames() {
        val cases = TestShared.fixture("logic/line_date_cases.json").getValue("cases").jsonArray.map { it.jsonObject }
        for (row in cases) {
            fun text(key: String) = row.getValue(key).jsonPrimitive.content
            val read = checkShiftLine(text("line"), row.getValue("answer").jsonObject, text("today"), "America/Halifax",
                deviceAnswer = row["device_answer"]?.jsonPrimitive?.booleanOrNull == true)
            val expected = row.getValue("dates").takeIf { it != JsonNull }?.jsonArray?.map { it.jsonPrimitive.content }
            assertEquals(expected, read?.map { it.getValue("date").jsonPrimitive.content }, text("name"))
        }
    }
}
