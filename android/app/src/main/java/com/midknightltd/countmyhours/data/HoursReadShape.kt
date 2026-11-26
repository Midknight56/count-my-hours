package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.stubFields
import com.midknightltd.hybridkit.guard.*
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

internal const val SHIFT_READER = "f1_shift"
internal const val SCHEDULE_READER = "f2_schedule"
internal const val STUB_READER = "f3_stub"

internal fun featureSchema(id: String) = "ai/$id.schema.json"

private val shiftClock = Regex("""/shifts/\d+/(start|end)""")
private val scheduleClock = Regex("""/days/\d+/(start|end)""")
private val compactClock = Regex("""(?:[01]\d|2[0-3])\d{2}""")
private val shiftItem = Regex("""/shifts/\d+""")
private val endOfDay = Regex("24:?00")
private val hourUnits = listOf("h", "hr", "hrs", "hour", "hours")
private val currency = listOf("$")
private val hourlyCurrency = Regex("""(\${'$'}[\d,.]+)\s*(?:/\s*(?:h|hr|hrs|hour)|per hour)""", RegexOption.IGNORE_CASE)

private fun shiftValue(path: String, text: String): JsonPrimitive? {
    if (!shiftClock.matches(path) || path.endsWith("/start") && endOfDay.matches(text.trim())) return null
    return ValueReaders.time(text)?.let(::JsonPrimitive)
}

private fun scheduleValue(path: String, text: String): JsonPrimitive? {
    if (!scheduleClock.matches(path) || !compactClock.matches(text.trim())) return null
    return ValueReaders.time(text)?.let(::JsonPrimitive)
}

private fun stubValue(path: String, text: String): JsonPrimitive? = when (path) {
    "/regular_hours/value", "/overtime_hours/value" -> ValueReaders.number(text, hourUnits)
    "/rate/value" -> ValueReaders.number(hourlyCurrency.matchEntire(text.trim())?.groupValues?.get(1) ?: text, currency)
    "/gross/value" -> ValueReaders.number(text, currency)
    else -> null
}?.let(::JsonPrimitive)

internal val hoursDeviceRepair = mapOf<String, DeviceValueReader?>(
    SHIFT_READER to ::shiftValue, SCHEDULE_READER to ::scheduleValue, STUB_READER to ::stubValue,
)

internal data class HoursShape(val data: JsonObject, val leftOut: List<LeftOut> = emptyList())

internal fun SchemaGuard.checkedHoursShape(file: String, text: String, repair: Boolean = false,
    retype: DeviceValueReader? = null): HoursShape? {
    val row = shape(file, text) as? JsonObject ?: return null
    if (!repair) return HoursShape(row).takeIf { check(file, row).ok }
    if (file == featureSchema(SCHEDULE_READER)) {
        if (check(file, row).ok) return HoursShape(row)
        // Only use repair when a compact clock actually needs retyping.
        var retyped = false
        val result = salvageDeviceAnswer(file, row) { path, value ->
            retype?.invoke(path, value)?.also { retyped = retyped || it.content != value }
        }
        if (!retyped || result !is SalvageResult.Ok) return null
        return (result.value as? JsonObject)?.let { HoursShape(it, result.leftOut) }
    }
    // A missing fact is an empty stub field. An unrelated object is still refused.
    val blank = if (file == featureSchema(STUB_READER) && stubFields.keys.any(row::containsKey))
        stubFields.keys.filterNot(row::containsKey) else emptyList()
    val fields = if (blank.isEmpty()) row else JsonObject(row + blank.associateWith { JsonNull })
    val result = salvageDeviceAnswer(file, fields, retype) as? SalvageResult.Ok ?: return null
    if (file == featureSchema(SHIFT_READER) && result.leftOut.any { shiftItem.matches(it.path) }) return null
    return (result.value as? JsonObject)?.let {
        HoursShape(it, result.leftOut + blank.map { key -> LeftOut("/$key", JsonNull) })
    }
}
