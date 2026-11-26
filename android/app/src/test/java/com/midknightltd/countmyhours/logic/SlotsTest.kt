package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class SlotsTest {
    @Test fun fillsTheSharedNoteCases() {
        TestShared.install()
        for (row in TestShared.cases(TestShared.fixture("logic/note_fill_cases.json"), "cases")) {
            val values = row.obj("values").mapValues { it.value.jsonPrimitive.content }
            assertTrue(checkNote(row.obj("template")), row.word("name"))
            assertEquals(row.obj("filled"), fillNote(row.obj("template"), values), row.word("name"))
        }
    }

    @Test fun rejectsDigitsAndBlocksUnfilledSlots() {
        TestShared.install()
        val row = TestShared.fixture("logic/pay.json").obj("note")
        val template = row.obj("template")
        val values = row.obj("values").mapValues { it.value.jsonPrimitive.content }
        assertFalse(checkNote(row.obj("digits")))
        assertFalse(checkNote(JsonObject(template + ("subject" to JsonPrimitive("Hours ２ for {{PERIOD}}")))))
        assertTrue(checkNote(template))
        assertNull(fillNote(template, values + ("GAP_MONEY" to "")))
        assertNull(fillNote(template, values + ("GAP_MONEY" to "{{EXTRA}}")))
        assertEquals(row.obj("filled"), fillNote(template, values))
        assertNotNull(fillNote(builtinNote(), values))
        for (name in listOf("f5_good", "f5_bad")) {
            val fx = TestShared.fixture("ai/$name.json")
            assertEquals(fx.getValue("expected").jsonPrimitive.boolean, checkNote(fx.obj("answer")))
        }
    }
}
