package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put

private val clock by lazy { Shared.json("tables/schedule_clock.json") }
private val marked by lazy { Regex(clock.word("marked")!!, RegexOption.IGNORE_CASE) }
private val colon by lazy { Regex(clock.word("colon")!!) }
private val compact by lazy { Regex(clock.word("compact")!!) }

private enum class ClockStyle { MARKED, CLOCK_24, UNMARKED }
private data class CopiedTime(val text: String, val style: ClockStyle)

private fun copiedTime(text: String): CopiedTime? {
    val time = text.trim()
    marked.matchEntire(time)?.let {
        val (hour, minutes, period) = it.destructured
        val hour24 = hour.toInt() % 12 + if (period.equals("p", ignoreCase = true)) 12 else 0
        return CopiedTime(hour24.toString().padStart(2, '0') + ":" + minutes.ifEmpty { "00" }, ClockStyle.MARKED)
    }
    compact.matchEntire(time)?.let {
        val (hour, minutes) = it.destructured
        return CopiedTime("$hour:$minutes", ClockStyle.CLOCK_24)
    }
    val (hour, minutes) = colon.matchEntire(time)?.destructured ?: return null
    // A leading zero, midnight or an hour after noon signals a 24-hour clock.
    val style = if (hour.startsWith('0') && hour.length == 2 || hour.toInt() == 0 || hour.toInt() > 12)
        ClockStyle.CLOCK_24 else ClockStyle.UNMARKED
    return CopiedTime(hour.padStart(2, '0') + ":" + minutes, style)
}

private fun minutes(time: String) = time.take(2).toInt() * 60 + time.takeLast(2).toInt()

private fun checkedTime(copied: CopiedTime?, proposed: String): String? {
    if (copied == null) return null
    if (copied.style != ClockStyle.UNMARKED) return copied.text
    return proposed.takeIf { clockTime.matches(it) && minutes(copied.text) % 720 == minutes(it) % 720 }
}

private fun checkedPair(startWritten: String?, endWritten: String?, start: String, end: String): Pair<String, String> {
    val a = copiedTime(startWritten.orEmpty())
    val b = copiedTime(endWritten.orEmpty())
    if (startWritten == null || endWritten == null) {
        return checkedTime(a, "").orEmpty() to checkedTime(b, "").orEmpty()
    }
    val from = checkedTime(a, start) ?: return "" to ""
    val to = checkedTime(b, end) ?: return "" to ""
    val duration = (minutes(to) - minutes(from) + 1440) % 1440
    val inferred = a?.style == ClockStyle.UNMARKED || b?.style == ClockStyle.UNMARKED
    if (duration == 0 || inferred && duration !in 15..960) return "" to ""
    return from to to
}

// Older answers put the written times directly in start and end.
private fun legacyPair(start: String, end: String): Pair<String, String> {
    val from = checkedTime(copiedTime(start), "").orEmpty()
    val to = checkedTime(copiedTime(end), "").orEmpty()
    return if (from == to) "" to "" else from to to
}

private val placeholderDay = Regex("<[^>]+>")
internal fun usableScheduleDay(day: String) = day.isNotBlank() && !placeholderDay.matches(day.trim())

fun checkSchedule(answer: JsonObject, copied: Boolean = false): List<JsonObject> = answer.objects("days").mapNotNull { row ->
    val day = row.word("day")?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
    if (copied) {
        if (!usableScheduleDay(day)) return@mapNotNull null
        val start = row.word("start").orEmpty()
        val end = row.word("end").orEmpty()
        val startWritten = row.word("start_written")
        val endWritten = row.word("end_written")
        val (from, to) = if (startWritten != null || endWritten != null)
            checkedPair(startWritten, endWritten, start, end) else legacyPair(start, end)
        return@mapNotNull buildJsonObject {
            put("day", day)
            put("start", from)
            put("end", to)
        }
    }
    val start = row.word("start")?.takeIf(clockTime::matches) ?: return@mapNotNull null
    val end = row.word("end")?.takeIf(clockTime::matches) ?: return@mapNotNull null
    if (start == end) return@mapNotNull null
    JsonObject(row.filterKeys { it in setOf("day", "start", "end") })
}
