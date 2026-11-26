package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

fun checkSchedule(answer: JsonObject, device: Boolean = false): List<JsonObject> = answer.objects("days").mapNotNull { row ->
    val day = row.word("day")?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
    val start = row.word("start")?.takeIf(clockTime::matches) ?: return@mapNotNull null
    val end = row.word("end")?.takeIf(clockTime::matches) ?: return@mapNotNull null
    if (start == end) return@mapNotNull null
    val span = (minutes(end) - minutes(start) + 1440) % 1440
    val needsTimes = device && span !in 15..960
    JsonObject(mapOf("day" to JsonPrimitive(day), "start" to JsonPrimitive(if (needsTimes) "" else start),
        "end" to JsonPrimitive(if (needsTimes) "" else end)))
}

private fun minutes(clock: String) = clock.take(2).toInt() * 60 + clock.drop(3).toInt()
