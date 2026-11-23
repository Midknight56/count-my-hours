package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.*
import kotlinx.serialization.json.*

fun Core.shiftRecords(): List<ShiftRecord> {
    val rows = workspace.value.domainRecords
    return rows.filterKeys { it.startsWith("shifts/") && it.count { char -> char == '/' } == 1 }
        .map { (key, row) -> ShiftRecord(row, revisionsAt(rows, key)) }
        .sortedByDescending { it.shift.word("start") }
}

fun Core.saveShift(proposal: JsonObject, source: String, planned: Boolean = false): JsonObject? =
    saveShifts(listOf(proposal), source, planned)?.single()

fun Core.saveShifts(proposals: List<JsonObject>, source: String, planned: Boolean = false): List<JsonObject>? {
    if (proposals.isEmpty()) return null
    val workspaceId = workspace.value.record?.id ?: return null
    val entered = now()
    val rows = proposals.associate { proposal ->
        val id = newId()
        val input = proposal.with("id" to JsonPrimitive(id), "source" to JsonPrimitive(source), "planned" to JsonPrimitive(planned),
            "struck" to JsonPrimitive(false), "note" to JsonPrimitive(proposal.word("note").orEmpty()))
        val shift = runCatching { addShift(input, entered).shift }.getOrNull() ?: return null
        "shifts/$id" to shift
    }
    if (!save({ current ->
        if (current.record?.id != workspaceId) null else current.copy(domainRecords = current.domainRecords + rows)
    }, *rows.keys.toTypedArray())) return null
    rows.values.forEach { telemetry.log("shift_save", mapOf("source" to source)) }
    if (planned) telemetry.log("schedule_confirm", mapOf("rows" to rows.size.coerceAtMost(999)))
    return rows.values.toList()
}

fun Core.workedAsPlanned(id: String): Boolean =
    changeHoursShift(id, buildJsonObject { put("planned", false) }, "worked_as_planned")

fun Core.changeHoursShift(id: String, patch: JsonObject, action: String = "edit"): Boolean {
    val key = "shifts/$id"
    val at = now()
    val workspaceId = workspace.value.record?.id ?: return false
    val snapshot = workspace.value.domainRecords
    val original = snapshot[key]?.let { ShiftRecord(it, revisionsAt(snapshot, key)) } ?: return false
    if (original.shift.flag("struck")) return false
    if (action == "worked_as_planned" &&
        (!original.shift.flag("planned") || original.shift.word("end").orEmpty().take(10) >= today())) return false
    val updated = runCatching {
        if (action == "delete") strikeShift(original, at, newId())
        else editShift(original, patch, at, List(patch.size) { newId() })
    }.getOrNull() ?: return false
    val changes = updated.revisions.drop(original.revisions.size)
    if (changes.isEmpty()) return true
    val records = changes.associateBy { revisionKey(key, it.word("id").orEmpty()) } + (key to updated.shift)
    // One shell journal save keeps the shift and its revision rows together.
    val ok = save({ current ->
        if (current.record?.id != workspaceId || current.domainRecords[key] != original.shift) null
        else current.copy(domainRecords = current.domainRecords + records)
    }, *records.keys.toTypedArray())
    telemetry.log("shift_change", mapOf("action" to action, "result" to if (ok) "success" else "failed"))
    return ok
}
