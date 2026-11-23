package com.midknightltd.countmyhours.logic

import kotlinx.serialization.json.*

private val writtenTime = Regex("""\b(\d{1,2})(?::([0-5]\d))?(?:\s*([ap])\.?m\.?)?(?![\d:])""", RegexOption.IGNORE_CASE)
private val meridiem = Regex("""^\s+([ap]\.?m\.?)\b""", RegexOption.IGNORE_CASE)
private val timePart = Regex("""[\p{L}\p{N}:]""")
private val halfHour = Regex("""\b(?:half(?:[ -]an?)?|a half)[ -]hour\b""", RegexOption.IGNORE_CASE)
private val oneHour = Regex("""\b(?:a|one)[ -]hour\b""", RegexOption.IGNORE_CASE)
private val quarterHour = Regex("""\b(?:a[ -])?quarter(?:[ -]of)?(?:[ -]an?)?[ -]hour\b""", RegexOption.IGNORE_CASE)
private val numberedBreak = Regex("""\b(\d+(?:\.\d+)?)[ -]*(minutes?|mins?|hours?|hrs?)\b""", RegexOption.IGNORE_CASE)

private fun timeAppears(quote: String, time: String): Boolean {
    if (!clockTime.matches(time)) return false
    val hour = time.take(2).toInt()
    val minute = time.takeLast(2).toInt()
    return writtenTime.findAll(quote).any { hit ->
        val (h, m, half) = hit.destructured
        val source = h.toInt()
        m.ifEmpty { "0" }.toInt() == minute && when {
            half.isNotEmpty() -> source in 1..12 && source % 12 + (if (half.equals("p", true)) 12 else 0) == hour
            else -> source == hour || source in 1..12 && source == (hour + 11) % 12 + 1
        }
    }
}

private fun timeQuoteEnd(line: String, quote: String, time: String, from: Int): Int {
    if (quote.isBlank()) return -1
    var start = line.indexOf(quote, from)
    fun part(char: Char?) = char != null && timePart.matches(char.toString())
    while (start >= 0) {
        val end = start + quote.length
        val joins = part(line.getOrNull(start - 1)) && part(quote.first()) || part(line.getOrNull(end)) && part(quote.last())
        if (!joins && timeAppears(quote + meridiem.find(line.substring(end))?.value.orEmpty(), time)) return end
        start = line.indexOf(quote, start + 1)
    }
    return -1
}

private fun breakAppears(quote: String, minutes: Int): Boolean = when {
    halfHour.containsMatchIn(quote) -> minutes == 30
    oneHour.containsMatchIn(quote) -> minutes == 60
    quarterHour.containsMatchIn(quote) -> minutes == 15
    else -> numberedBreak.findAll(quote).any {
        val (value, unit) = it.destructured
        value.toDouble() * (if (unit.startsWith("h", true)) 60 else 1) == minutes.toDouble()
    }
}

fun shiftFromTimes(date: String, start: String, end: String, pause: Int, zone: String): JsonObject? {
    if (calendarDay(date) == null) return null
    val first = localStamp(date, start, zone) ?: return null
    val last = localStamp(if (end <= start) addDays(date, 1) else date, end, zone) ?: return null
    return buildJsonObject { put("date", date); put("start", first); put("end", last); put("unpaid_break_min", pause) }
        .takeIf { shiftMinutes(it) != null }
}

fun checkShiftLine(line: String, answer: JsonObject, today: String, zone: String): List<JsonObject>? {
    val items = answer["shifts"] as? JsonArray ?: return null
    var previousEnd = 0
    return items.mapIndexed { index, item ->
        val row = item as? JsonObject ?: return null
        val ref = row.word("day_ref") ?: return null
        val start = row.word("start") ?: return null
        val end = row.word("end") ?: return null
        val pause = row.integer("break_min")?.takeIf { it >= 0 } ?: return null
        val quotes = row.shape("quotes") ?: return null
        val first = timeQuoteEnd(line, quotes.word("start").orEmpty(), start, previousEnd)
        val endQuoteEnd = if (first < 0) -1 else timeQuoteEnd(line, quotes.word("end").orEmpty(), end, first)
        if (endQuoteEnd < 0) return null
        if (!ref.equals("today", true) && !line.contains(ref, true)) return null
        val next = items.getOrNull(index + 1) as? JsonObject
        val nextQuote = next?.shape("quotes")?.word("start").orEmpty()
        val nextStart = if (next == null) line.length
            else timeQuoteEnd(line, nextQuote, next.word("start").orEmpty(), endQuoteEnd) - nextQuote.length
        val breakRegionEnd = maxOf(endQuoteEnd, nextStart)
        val writtenBreak = readWrittenBreak(line.substring(previousEnd, breakRegionEnd))
        previousEnd = breakRegionEnd
        if (writtenBreak == null && pause > 0) {
            val evidence = quotes.word("break_min") ?: line
            if (!line.contains(evidence) || !breakAppears(evidence, pause)) return null
        }
        val shift = shiftFromTimes(resolveDayRef(ref, today) ?: return null, start, end, writtenBreak ?: pause, zone) ?: return null
        if ((shiftMinutes(shift) ?: 0) !in 1..(16 * 60)) return null
        shift
    }
}

fun shiftCloudPreview(line: String, today: String, private: Map<String, String>): JsonObject? {
    if (calendarDay(today) == null || containsPrivate(line, private.filterKeys { it !in privateNameFields })) return null
    val clean = removeNames(line, private).trim()
    if (clean.isEmpty() || containsPrivate(clean, private)) return null
    return buildJsonObject {
        put("line", clean)
        put("date", today)
        put("weekday", weekdays[weekday(today)])
    }
}

fun shiftCloudBody(line: String, today: String, private: Map<String, String>, approved: JsonObject?): JsonObject? =
    shiftCloudPreview(line, today, private)?.takeIf { it == approved }
