package com.midknightltd.countmyhours.logic

import java.time.LocalDate
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive

private val ranges by lazy {
    Shared.json("tables/stub_period_ranges.json").getValue("patterns").jsonArray
        .map { Regex(it.jsonPrimitive.content, RegexOption.IGNORE_CASE) }
}
private val dayOnly = Regex("""(\d{1,2})(?:st|nd|rd|th)?""", RegexOption.IGNORE_CASE)
private const val SLASH_TOKEN = """(?<![\d/])\d{1,2}/\d{1,2}/\d{4}(?![\d/])"""
private val slashToken = Regex(SLASH_TOKEN)
private val slashRange = Regex("""($SLASH_TOKEN)\s*(?:[-–—]|\b(?:to|through|thru|until)\b)\s*($SLASH_TOKEN)""",
    RegexOption.IGNORE_CASE)

internal data class PeriodEndpoint(val value: String, val quote: String)

private fun slashParts(token: String) = token.split('/').map(String::toInt)

private fun slashDates(first: String, last: String): List<String>? {
    val (a, b, y) = slashParts(first)
    val (c, d, z) = slashParts(last)
    val dayFirst = a > 12 || c > 12
    val monthFirst = b > 12 || d > 12
    if (dayFirst == monthFirst || y == 0 || z == 0) return null
    fun date(year: Int, a: Int, b: Int) = writtenDate(
        "${year.toString().padStart(4, '0')}/${if (dayFirst) b else a}/${if (dayFirst) a else b}")
    val start = date(y, a, b) ?: return null
    val end = date(z, c, d) ?: return null
    val span = LocalDate.parse(end).toEpochDay() - LocalDate.parse(start).toEpochDay()
    return if (span in 1L..62L) listOf(start, end) else null
}

private fun covers(text: String, quote: String, from: Int, length: Int): Boolean {
    if (quote.isBlank()) return false
    var at = text.indexOf(quote)
    while (at in 0..from) {
        if (at + quote.length >= from + length) return true
        at = text.indexOf(quote, at + 1)
    }
    return false
}

private data class SlashRange(val tokens: List<String>, val supported: List<Boolean>)

/** A null list means the answer does not refer to a slash date range. */
internal fun slashPeriod(fields: List<PeriodEndpoint?>, text: String?): List<PeriodEndpoint?>? {
    val evidence = text ?: fields.joinToString("\n\n") { it?.quote.orEmpty() }
    val candidates = mutableMapOf<List<List<Int>>, SlashRange>()
    fun add(tokens: List<String>, supported: List<Boolean>) {
        if (supported.none { it }) return
        val key = tokens.map(::slashParts)
        val prior = candidates[key]
        candidates[key] = SlashRange(tokens, supported.mapIndexed { i, value -> value || prior?.supported?.get(i) == true })
    }
    for (match in slashRange.findAll(evidence)) {
        val groups = listOf(match.groups[1]!!, match.groups[2]!!)
        add(groups.map { it.value }, fields.mapIndexed { i, field ->
            val token = groups[i]
            field != null && covers(evidence, field.quote, token.range.first, token.value.length)
        })
    }
    if (candidates.isEmpty() && text == null) {
        // A photo answer can quote the two requested period endpoints separately.
        val tokens = fields.map { slashToken.findAll(it?.quote.orEmpty()).singleOrNull()?.value }
        if (tokens.all { it != null }) add(tokens.filterNotNull(), listOf(true, true))
    }
    if (candidates.isEmpty()) return null
    val (tokens, supported) = candidates.values.singleOrNull() ?: return listOf(null, null)
    val dates = slashDates(tokens[0], tokens[1]) ?: return listOf(null, null)
    return fields.mapIndexed { i, field ->
        if (!supported[i] || field == null) return@mapIndexed null
        val value = field.value.trim()
        val sameDate = if (slashToken.matches(value)) slashParts(value) == slashParts(tokens[i])
            else writtenDate(value) == dates[i]
        field.copy(value = dates[i]).takeIf { sameDate }
    }
}

/** The quote must cover the endpoint itself. Its year comes only from that same written range. */
internal fun datedByRange(text: String, quote: String, value: String, startSide: Boolean): String? {
    fun shortDay(words: String) = dayOnly.matchEntire(words)?.groupValues?.get(1)?.padStart(2, '0')
    return ranges.asSequence().flatMap { it.findAll(text) }.mapNotNull { found ->
        val (first, firstYear, last, lastYear) = found.destructured
        val from = writtenDate(first, "2000")?.drop(5)
        val to = writtenDate(last, "2000")?.drop(5)
        val start = from ?: to?.let { monthDay -> shortDay(first)?.let { day -> monthDay.take(3) + day } }
            ?: return@mapNotNull null
        val end = to ?: from?.let { monthDay -> shortDay(last)?.let { day -> monthDay.take(3) + day } }
            ?: return@mapNotNull null
        val year = firstYear.ifEmpty { (lastYear.toInt() - if (start > end) 1 else 0).toString().padStart(4, '0') }
        val startDate = writtenDate("$year-$start") ?: return@mapNotNull null
        val endDate = writtenDate("$lastYear-$end") ?: return@mapNotNull null
        if (startDate > endDate) return@mapNotNull null
        val date = if (startSide) startDate else endDate
        val words = if (startSide) first else last
        val offset = found.range.first +
            if (startSide) 0 else found.value.lastIndexOf(last, found.value.length - lastYear.length - 1)
        date.takeIf { writtenDate(value, date.take(4)) == date && covers(text, quote, offset, words.length) }
    }.distinct().singleOrNull()
}
