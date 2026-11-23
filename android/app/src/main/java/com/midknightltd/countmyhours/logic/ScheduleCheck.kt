package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.JsonObject

fun checkSchedule(answer: JsonObject): List<JsonObject> = answer.objects("days").mapNotNull { row ->
    val day = row.word("day")?.takeIf { it.isNotBlank() } ?: return@mapNotNull null
    val start = row.word("start")?.takeIf(clockTime::matches) ?: return@mapNotNull null
    val end = row.word("end")?.takeIf(clockTime::matches) ?: return@mapNotNull null
    if (start == end) return@mapNotNull null
    JsonObject(row.filterKeys { it in setOf("day", "start", "end") })
}
