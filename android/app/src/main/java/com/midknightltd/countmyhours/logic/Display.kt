
package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.jsonPrimitive

private val displayMonths = listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")
private val displayDate = Regex("""^(\d{4})-(\d{2})-(\d{2})""")
private val displayTime = Regex("""T(\d{2}):(\d{2})""")

internal fun hoursText(key: String, vararg args: Pair<String, Any>): String {
    val text = Shared.json("tables/strings.domain.en.json").getValue(key).jsonPrimitive.content
    val values = args.toMap()
    return Regex("""\{([a-z]+)\}""").replace(text) { values[it.groupValues[1]]?.toString() ?: it.value }
}

private fun displayDay(stamp: String, year: Boolean): String {
    val (y, m, d) = requireNotNull(displayDate.find(stamp)).destructured
    val day = "${displayMonths[m.toInt() - 1]} ${d.toInt()}"
    return if (year) "$day, $y" else day
}

fun formatDay(date: String): String = displayDay(date, false)

fun formatDateRange(start: String, end: String): String {
    if (start.take(10) == end.take(10)) return formatDay(start)
    val year = start.take(4) != end.take(4)
    return hoursText("range", "start" to displayDay(start, year), "end" to displayDay(end, year))
}

fun formatTime(stamp: String): String {
    val (hour, minute) = requireNotNull(displayTime.find(stamp)).destructured
    val h = hour.toInt()
    val half = if (h < 12) "AM" else "PM"
    return "${(h + 11) % 12 + 1}:$minute $half"
}

fun formatTimeRange(start: String, end: String): String =
    hoursText("range", "start" to formatTime(start), "end" to formatTime(end))

fun formatWeekOf(date: String): String = hoursText("s09.week", "date" to formatDay(date))
