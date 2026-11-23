package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class RecordTest {
    @Test fun enteredAtIsFixedAndCsvMatches() {
        TestShared.install()
        val fx = TestShared.fixture("logic/record.json")
        val edit = fx.obj("edit")
        val first = addShift(fx.obj("shift"), fx.str("entered_at"))
        val edited = editShift(first, buildJsonObject {
            put("note", edit.str("note")); put("entered_at", edit.str("at"))
        }, edit.str("at"), listOf("edit"))
        val deleted = strikeShift(edited, fx.str("strike_at"), "delete")
        assertTrue(first.revisions.isEmpty())
        assertEquals(fx.str("entered_at"), edited.shift.str("entered_at"))
        assertEquals(fx.str("entered_at"), deleted.shift.str("entered_at"))
        assertTrue(deleted.shift["struck"]!!.jsonPrimitive.boolean)
        assertEquals(fx.rows("revisions"), deleted.revisions)
        val expected = fx.getValue("csv").jsonArray.joinToString("\r\n", postfix = "\r\n") { it.jsonPrimitive.content }
        assertContentEquals(expected.toByteArray(), buildCsv(listOf(deleted)).toByteArray())
    }
}
