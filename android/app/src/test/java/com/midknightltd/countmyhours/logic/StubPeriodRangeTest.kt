package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.jsonObject
import org.junit.Before
import org.junit.Test
import kotlin.test.assertEquals

class StubPeriodRangeTest {
    @Before fun setUp() = TestShared.install()

    @Test fun checksRecordedAndShortPayPeriods() {
        for (row in TestShared.cases(TestShared.fixture("logic/stub_period_ranges.json"), "cases")) {
            val checked = checkStub(row.getValue("answer").jsonObject, row.word("source"), row.word("device") == "true")
            assertEquals(row["expected"], checked[row.word("side")!!], row.word("name"))
        }
    }
}
