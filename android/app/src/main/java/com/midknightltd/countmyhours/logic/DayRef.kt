package com.midknightltd.countmyhours.logic

import java.time.LocalDate
import java.util.Locale

internal val weekdays = listOf("Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday")
private val months = listOf("january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december")
private val isoDay = Regex("""\d{4}-\d{2}-\d{2}""")
private val ymd = Regex("""(\d{4})[/-](\d{1,2})[/-](\d{1,2})""")
private val numeric = Regex("""(\d{1,2})[/-](\d{1,2})(?:[/-](\d{4}))?""")
private val monthFirst = Regex("""([a-z]+)\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?""")
private val dayFirst = Regex("""(\d{1,2})(?:st|nd|rd|th)?\s+([a-z]+)\.?(?:,?\s+(\d{4}))?""")

internal fun calendarDay(date: String?) = date?.takeIf(isoDay::matches)?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
fun addDays(date: String, days: Int): String = requireNotNull(calendarDay(date)).plusDays(days.toLong()).toString()
fun weekday(date: String): Int = requireNotNull(calendarDay(date)).dayOfWeek.value % 7
fun weekOf(date: String, start: Int): String = addDays(date, -Math.floorMod(weekday(date) - start, 7))

private fun calendarDate(year: String, month: String, day: String): String? =
    calendarDay("$year-${month.padStart(2, '0')}-${day.padStart(2, '0')}")?.toString()

fun writtenDate(text: String, currentYear: String? = null): String? {
    val word = text.trim().lowercase(Locale.ROOT)
    if (calendarDay(word) != null) return word
    ymd.matchEntire(word)?.destructured?.let { (year, month, day) -> return calendarDate(year, month, day) }
    numeric.matchEntire(word)?.destructured?.let { (month, day, year) ->
        return calendarDate(year.ifEmpty { currentYear ?: return null }, month, day)
    }
    val first = monthFirst.matchEntire(word)
    val match = first ?: dayFirst.matchEntire(word) ?: return null
    val name = match.groupValues[if (first == null) 2 else 1]
    val day = match.groupValues[if (first == null) 1 else 2]
    val year = match.groupValues[3].ifEmpty { currentYear ?: return null }
    val month = months.indexOfFirst { it == name || it.take(3) == name } + 1
    return calendarDate(year, month.toString(), day)
}

fun resolveDayRef(ref: String, today: String): String? {
    if (calendarDay(today) == null) return null
    val word = ref.trim().lowercase(Locale.ROOT)
    if (word == "today") return today
    if (word == "yesterday") return addDays(today, -1)
    val day = weekdays.indexOfFirst { it.equals(word, ignoreCase = true) }
    return if (day >= 0) weekOf(today, day) else writtenDate(word, today.take(4))
}
