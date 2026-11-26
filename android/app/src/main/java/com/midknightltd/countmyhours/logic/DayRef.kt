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

private val weekdayWords = Regex("""\b(?:sunday|monday|tuesday|wednesday|thursday|friday|saturday|sun|mon|tues|tue|weds|wed|thurs|thur|thu|fri|sat)\b\.?""")

/** A schedule column heading as a date: "Mon 11/30", "Nov 30 (Mon)", "12/1". With no year written it is the one
 * nearest to today, so a January column read in December is next year. A weekday alone is left to resolveDayRef. */
fun scheduleDate(day: String, today: String): String? {
    val now = calendarDay(today) ?: return null
    val rest = day.lowercase(Locale.ROOT).replace(weekdayWords, " ").replace(Regex("""[(),]"""), " ")
        .replace(Regex("""\s+"""), " ").trim()
    if (rest.isEmpty() || rest == "today" || rest == "yesterday") return resolveDayRef(rest.ifEmpty { day }, today)
    // A written year gives the same date three times.
    return (-1..1).mapNotNull { writtenDate(rest, (now.year + it).toString()) }
        .minByOrNull { kotlin.math.abs(requireNotNull(calendarDay(it)).toEpochDay() - now.toEpochDay()) }
}

private val lineDate = Regex(
    listOf(
        """\b\d{4}-\d{1,2}-\d{1,2}\b""",
        """\b((?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?))\b\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?![\d]|:\d)(?:,?\s+(\d{4})\b)?""",
        """\b(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?((?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:tember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?))\b\.?(?:,?\s+(\d{4})\b)?""",
        """(?<![\d/])(\d{1,2})/(\d{1,2})(?:/(\d{4}))?(?![\d/])(?!\s*(?:an?\s+)?(?:hours?|hrs?|h\b|days?|of\b))""",
        """\b(\d{1,2})-(\d{1,2})-(\d{4})\b""",
    ).joinToString("|") { "(?:$it)" },
    RegexOption.IGNORE_CASE,
)

/**
 * The dates a typed shift line writes out, each with the dates it can mean: one for 2026-11-02, Nov 2 or 2 November,
 * two for a number date such as 11/02. A weekday alone is not a written date, "1/2 hour" is not one, and "may" counts
 * as a month only with its capital.
 */
fun lineDates(line: String, today: String): List<List<String>> {
    val year = today.take(4)
    return lineDate.findAll(line).mapNotNull { hit ->
        fun part(index: Int) = hit.groups[index]?.value
        val month = part(1) ?: part(5)
        val first = part(7) ?: part(10)
        val readings = if (month != null) {
            if (month.lowercase(Locale.ROOT) == "may" && month != "May") return@mapNotNull null
            val written = part(3) ?: part(6)
            listOf(writtenDate(month + " " + (part(2) ?: part(4)) + (written?.let { " $it" } ?: ""), year))
        } else if (first != null) {
            val second = requireNotNull(part(8) ?: part(11))
            val written = part(9) ?: part(12) ?: year
            listOf(calendarDate(written, first, second), calendarDate(written, second, first))
        } else listOf(writtenDate(hit.value))
        readings.filterNotNull().distinct().takeIf { it.isNotEmpty() }
    }.toList()
}

fun resolveDayRef(ref: String, today: String): String? {
    if (calendarDay(today) == null) return null
    val word = ref.trim().lowercase(Locale.ROOT)
    if (word == "today") return today
    if (word == "yesterday") return addDays(today, -1)
    val day = weekdays.indexOfFirst { it.equals(word, ignoreCase = true) }
    return if (day >= 0) weekOf(today, day) else writtenDate(word, today.take(4))
}
