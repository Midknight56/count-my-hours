package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonPrimitive

private val ranges by lazy {
    Shared.json("tables/stub_period_ranges.json").getValue("patterns").jsonArray
        .map { Regex(it.jsonPrimitive.content, RegexOption.IGNORE_CASE) }
}
private val dayOnly = Regex("""(\d{1,2})(?:st|nd|rd|th)?""", RegexOption.IGNORE_CASE)

/** The quote must cover the endpoint itself. Its year comes only from that same written range. */
internal fun datedByRange(text: String, quote: String, value: String, startSide: Boolean): String? {
    fun covered(from: Int, to: Int): Boolean {
        var at = text.indexOf(quote)
        while (at in 0..from) {
            if (at + quote.length >= to) return true
            at = text.indexOf(quote, at + 1)
        }
        return false
    }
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
        date.takeIf { writtenDate(value, date.take(4)) == date && covered(offset, offset + words.length) }
    }.distinct().singleOrNull()
}
