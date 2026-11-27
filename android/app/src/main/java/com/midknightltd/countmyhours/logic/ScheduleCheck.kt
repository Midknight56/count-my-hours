package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

private val spaces = Regex("""\s+""")
private fun dayKey(day: String) = day.trim().lowercase().replace(spaces, " ")

fun checkSchedule(answer: JsonObject, device: Boolean = false): List<JsonObject> {
    val rows = answer.objects("days").mapNotNull { row ->
        val day = row.word("day")?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
        val start = row.word("start")?.takeIf(clockTime::matches) ?: return@mapNotNull null
        val end = row.word("end")?.takeIf(clockTime::matches) ?: return@mapNotNull null
        if (start == end) null else Triple(day, start, end)
    }
    val previousEnds = mutableMapOf<String, Int>()
    val conflicting = mutableSetOf<String>()
    if (device) {
        for ((day, start, end) in rows) {
            val key = dayKey(day)
            val first = minutes(start)
            if (first < (previousEnds[key] ?: 0)) conflicting.add(key)
            previousEnds[key] = first + duration(start, end)
        }
    }
    return rows.map { (day, start, end) ->
        val needsTimes = device && (dayKey(day) in conflicting || duration(start, end) !in 15..960)
        JsonObject(mapOf("day" to JsonPrimitive(day), "start" to JsonPrimitive(if (needsTimes) "" else start),
            "end" to JsonPrimitive(if (needsTimes) "" else end)))
    }
}

private fun duration(start: String, end: String) = (minutes(end) - minutes(start) + 1440) % 1440
private fun minutes(clock: String) = clock.take(2).toInt() * 60 + clock.drop(3).toInt()
