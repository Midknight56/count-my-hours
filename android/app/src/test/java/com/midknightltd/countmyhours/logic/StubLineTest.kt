package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

/** The same cases as the web's: shared/fixtures/logic/stub_line_cases.json. */
@RunWith(RobolectricTestRunner::class)
class StubLineTest {
    @Before fun setUp() = TestShared.install()

    private val cases get() = TestShared.fixture("logic/stub_line_cases.json").getValue("cases").jsonArray.map { it.jsonObject }

    @Test fun aPastedStubWhoseQuoteIsOnlyTheLabel() {
        for (row in cases) {
            val checked = checkStub(row.getValue("answer").jsonObject, row.getValue("source").jsonPrimitive.content)
            assertEquals(row.getValue("expected"), checked, row.getValue("name").jsonPrimitive.content)
        }
    }

    @Test fun nothingChangesForAPhoto() {
        val checked = checkStub(cases.first().getValue("answer").jsonObject)
        assertEquals(emptyList(), checked.values.filter { it != JsonNull })
    }
}
