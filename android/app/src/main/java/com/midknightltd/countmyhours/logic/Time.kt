package com.midknightltd.countmyhours.logic

import java.time.Instant
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlinx.serialization.json.*
import kotlin.math.roundToLong

internal fun JsonObject.word(key: String) = (get(key) as? JsonPrimitive)?.contentOrNull
internal fun JsonObject.integer(key: String) = (get(key) as? JsonPrimitive)?.intOrNull
internal fun JsonObject.flag(key: String) = (get(key) as? JsonPrimitive)?.booleanOrNull == true
internal fun JsonObject.shape(key: String) = get(key) as? JsonObject
internal fun JsonObject.objects(key: String) = (get(key) as? JsonArray)?.mapNotNull { it as? JsonObject }.orEmpty()
internal fun JsonObject.with(vararg fields: Pair<String, JsonElement>) = JsonObject(this + fields.toMap())

internal val clockTime = Regex("""(?:[01]\d|2[0-3]):[0-5]\d""")
private val offsetPattern = Regex("""Z|[+-](?:[01]\d|2[0-3]):[0-5]\d""")
private val timeStamp = Regex("""(\d{4}-\d{2}-\d{2})T((?:[01]\d|2[0-3]):[0-5]\d):00(?:\.0+)?(Z|[+-](?:[01]\d|2[0-3]):[0-5]\d)""")
private val stampFormat = DateTimeFormatter.ofPattern("uuuu-MM-dd'T'HH:mm:ss", Locale.ROOT)

private data class Stamp(val date: String, val minute: Long, val offset: Int)
private data class Bounds(val start: Stamp, val end: Stamp, val elapsed: Long, val pause: Int)

private fun offsetMinutes(offset: String): Int {
    if (offset == "Z") return 0
    val sign = if (offset.startsWith('-')) -1 else 1
    return sign * (offset.substring(1, 3).toInt() * 60 + offset.substring(4).toInt())
}

private fun stamp(text: String?): Stamp? {
    val (date, time, offsetText) = text?.let(timeStamp::matchEntire)?.destructured ?: return null
    val day = calendarDay(date) ?: return null
    val offset = offsetMinutes(offsetText)
    val minute = day.toEpochDay() * 1440 + LocalTime.parse(time).toSecondOfDay() / 60 - offset
    return Stamp(date, minute, offset)
}

private fun bounds(shift: JsonObject): Bounds? {
    val start = stamp(shift.word("start")) ?: return null
    val end = stamp(shift.word("end")) ?: return null
    val pause = shift.integer("unpaid_break_min") ?: return null
    val elapsed = end.minute - start.minute
    return Bounds(start, end, elapsed, pause).takeIf { elapsed in 1..Int.MAX_VALUE.toLong() && pause >= 0 && pause <= elapsed }
}

fun shiftMinutes(shift: JsonObject): Int? = bounds(shift)?.let { it.elapsed.toInt() - it.pause }

internal fun epochMinute(text: String?): Long? = stamp(text)?.minute

private fun zoned(minute: Long, zone: ZoneId) = Instant.ofEpochSecond(minute * 60).atZone(zone)

fun splitShiftDays(shift: JsonObject, timeZone: String? = null): Map<String, Int>? {
    val (start, end, elapsed, pause) = bounds(shift) ?: return null
    val zone = timeZone?.let(ZoneId::of)
    var date = zone?.let { zoned(start.minute, it).toLocalDate().toString() } ?: start.date
    val last = zone?.let { zoned(end.minute - 1, it).toLocalDate().toString() }
        ?: if (shift.word("end")?.substring(11, 16) == "00:00") addDays(end.date, -1) else end.date
    val work = elapsed - pause
    var previous = 0
    return buildMap {
        while (date <= last) {
            val next = addDays(date, 1)
            val midnight = requireNotNull(calendarDay(next))
            val boundary = when {
                date == last -> end.minute
                zone != null -> midnight.atStartOfDay(zone).toEpochSecond() / 60
                else -> midnight.toEpochDay() * 1440 - start.offset
            }
            val cumulative = ((boundary - start.minute) * work.toDouble() / elapsed).roundToLong().toInt()
            put(date, cumulative - previous)
            previous = cumulative
            date = next
        }
    }
}

private fun printStamp(minute: Long, offset: Int): String {
    val local = LocalDateTime.ofEpochSecond((minute + offset) * 60, 0, ZoneOffset.UTC)
    val magnitude = kotlin.math.abs(offset)
    val hours = (magnitude / 60).toString().padStart(2, '0')
    val minutes = (magnitude % 60).toString().padStart(2, '0')
    return local.format(stampFormat) + (if (offset < 0) "-" else "+") + "$hours:$minutes"
}

fun localStamp(date: String, time: String, zone: String): String? {
    val day = calendarDay(date) ?: return null
    if (!clockTime.matches(time)) return null
    val local = day.atTime(LocalTime.parse(time))
    val minute = local.toEpochSecond(ZoneOffset.UTC) / 60
    if (offsetPattern.matches(zone)) return printStamp(minute - offsetMinutes(zone), offsetMinutes(zone))
    val offsets = runCatching { ZoneId.of(zone).rules.getValidOffsets(local) }.getOrNull() ?: return null
    val offset = offsets.singleOrNull()?.totalSeconds?.div(60) ?: return null
    return printStamp(minute - offset, offset)
}

internal fun roundShift(shift: JsonObject, step: Int, timeZone: String?): JsonObject? {
    val (start, end, _, pause) = bounds(shift) ?: return null
    if (step == 0) return shift
    require(step in listOf(5, 6, 15))
    val zone = timeZone?.let(ZoneId::of)
    fun round(stamp: Stamp) = ((stamp.minute + stamp.offset).toDouble() / step).roundToLong() * step - stamp.offset
    fun print(at: Long, stamp: Stamp) = printStamp(at, zone?.let { zoned(at, it).offset.totalSeconds / 60 } ?: stamp.offset)
    val first = round(start)
    val last = round(end)
    if (last - first < pause) return null
    return shift.with("start" to JsonPrimitive(print(first, start)), "end" to JsonPrimitive(print(last, end)))
}

internal fun isPositiveShift(shift: JsonObject): Boolean =
    (stamp(shift.word("start"))?.minute ?: Long.MAX_VALUE) < (stamp(shift.word("end"))?.minute ?: Long.MIN_VALUE)
