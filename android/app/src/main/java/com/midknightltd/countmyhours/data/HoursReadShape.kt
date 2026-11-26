package com.midknightltd.countmyhours.data

import com.midknightltd.countmyhours.logic.stubFields
import com.midknightltd.hybridkit.guard.*
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

internal const val SHIFT_READER = "f1_shift"
internal const val SCHEDULE_READER = "f2_schedule"
internal const val STUB_READER = "f3_stub"

internal fun featureSchema(id: String) =
    if (id == SCHEDULE_READER) "ai/f2_schedule_device.schema.json" else "ai/$id.schema.json"

private val shiftClock = Regex("""/shifts/\d+/(start|end)""")
private val endOfDay = Regex("24:?00")
private val hourUnits = listOf("h", "hr", "hrs", "hour", "hours")
private val currency = listOf("$")
private val hourlyCurrency = Regex("""(\${'$'}[\d,.]+)\s*(?:/\s*(?:h|hr|hrs|hour)|per hour)""", RegexOption.IGNORE_CASE)

private fun shiftValue(path: String, text: String): JsonPrimitive? {
    if (!shiftClock.matches(path) || path.endsWith("/start") && endOfDay.matches(text.trim())) return null
    return ValueReaders.time(text)?.let(::JsonPrimitive)
}

private fun stubValue(path: String, text: String): JsonPrimitive? = when (path) {
    "/regular_hours/value", "/overtime_hours/value" -> ValueReaders.number(text, hourUnits)
    "/rate/value" -> ValueReaders.number(hourlyCurrency.matchEntire(text.trim())?.groupValues?.get(1) ?: text, currency)
    "/gross/value" -> ValueReaders.number(text, currency)
    else -> null
}?.let(::JsonPrimitive)

internal val hoursDeviceRepair = mapOf<String, DeviceValueReader?>(
    SHIFT_READER to ::shiftValue, SCHEDULE_READER to null, STUB_READER to ::stubValue,
)

internal data class HoursShape(val data: JsonObject, val leftOut: List<LeftOut> = emptyList())

internal fun SchemaGuard.checkedHoursShape(file: String, text: String, repair: Boolean = false,
    retype: DeviceValueReader? = null): HoursShape? {
    val row = shape(file, text) as? JsonObject ?: return null
    if (!repair) return HoursShape(row).takeIf { check(file, row).ok }
    // A missing fact is an empty stub field. An unrelated object is still refused.
    val blank = if (file == featureSchema(STUB_READER) && stubFields.keys.any(row::containsKey))
        stubFields.keys.filterNot(row::containsKey) else emptyList()
    val fields = if (blank.isEmpty()) row else JsonObject(row + blank.associateWith { JsonNull })
    val result = salvageDeviceAnswer(file, fields, retype) as? SalvageResult.Ok ?: return null
    return (result.value as? JsonObject)?.let {
        HoursShape(it, result.leftOut + blank.map { key -> LeftOut("/$key", JsonNull) })
    }
}
