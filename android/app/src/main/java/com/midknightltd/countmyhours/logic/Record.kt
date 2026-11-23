package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*

data class ShiftRecord(val shift: JsonObject, val revisions: List<JsonObject> = emptyList())

private val editable = listOf("date", "start", "end", "unpaid_break_min", "planned", "note")
private val shiftFields = editable + listOf("id", "source", "struck")

private fun validate(shift: JsonObject) {
    val date = shift.word("date")
    require(calendarDay(date) != null && date == shift.word("start")?.take(10) && shiftMinutes(shift) != null)
}

fun addShift(input: JsonObject, enteredAt: String): ShiftRecord {
    val shift = JsonObject(input.filterKeys { it in shiftFields } + ("entered_at" to JsonPrimitive(enteredAt)))
    validate(shift)
    return ShiftRecord(shift)
}

fun editShift(record: ShiftRecord, patch: JsonObject, at: String, revisionIds: List<String>): ShiftRecord {
    val updates = editable.filter { it in patch && patch[it] != record.shift[it] }
    val ids = record.revisions.mapNotNull { it.word("id") }.toMutableSet()
    val shift = JsonObject(record.shift + patch.filterKeys { it in updates })
    validate(shift)
    val revisions = updates.mapIndexed { index, field ->
        val id = revisionIds.getOrNull(index)
        require(!id.isNullOrEmpty() && ids.add(id))
        revision(id, record.shift.word("id").orEmpty(), field, record.shift.getValue(field), shift.getValue(field), at)
    }
    return ShiftRecord(shift, record.revisions + revisions)
}

fun strikeShift(record: ShiftRecord, at: String, id: String): ShiftRecord {
    if (record.shift.flag("struck")) return record
    require(id.isNotEmpty() && record.revisions.none { it.word("id") == id })
    return ShiftRecord(record.shift.with("struck" to JsonPrimitive(true)), record.revisions +
        revision(id, record.shift.word("id").orEmpty(), "struck", JsonPrimitive(false), JsonPrimitive(true), at))
}

private fun revision(id: String, target: String, field: String, old: JsonElement, new: JsonElement, at: String) =
    buildJsonObject {
        put("id", id)
        put("target", target)
        put("field", field)
        put("old", old)
        put("new", new)
        put("at", at)
    }
