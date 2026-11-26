package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.jsonObject
import org.junit.Before
import org.junit.Test
import kotlin.test.assertEquals

class StubRateTest {
    @Before fun setUp() = TestShared.install()

    @Test fun checksRecordedAndPremiumRates() {
        for (row in TestShared.cases(TestShared.fixture("logic/stub_rates.json"), "cases")) {
            val checked = checkStub(row.getValue("answer").jsonObject, row.word("source"))
            assertEquals(row["expected"], checked[row.word("field")!!], row.word("name"))
        }
    }
}
