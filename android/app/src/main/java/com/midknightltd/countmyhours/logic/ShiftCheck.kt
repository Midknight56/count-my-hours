package com.midknightltd.countmyhours.logic

import java.text.Normalizer
import kotlinx.serialization.json.*

private val writtenTime = Regex("""\b(\d{1,2})(?::([0-5]\d))?(?:\s*([ap])\.?m\.?)?(?![\d:]|m\b)""", RegexOption.IGNORE_CASE)
private val meridiem = Regex("""^\s+(?:[ap]\.?m\.?\b|in the (?:morning|afternoon|evening)\b)""", RegexOption.IGNORE_CASE)
private val timePart = Regex("""[\p{L}\p{N}:]""")
// Keep the names in longest-first order when one contains another. The morning phrases have no day offset.
private val relativeDay = Regex(
    """(?<![\p{L}\p{M}\p{N}_])(?:(?:la|esta|esa|aquella|cada|una|toda|alguna|otra|media|de)\s+mañana|""" +
        """(avant[\s\u2010\u2011-]hier|anteayer|antier|antes\s+de\s+ayer|day\s+before\s+yesterday)|(yesterday|hier|ayer)|(today|aujourd['’]hui|hoy)|""" +
        """(après[\s\u2010\u2011-]demain|pasado\s+mañana)|(demain|mañana))(?![\p{L}\p{M}\p{N}_])""",
)
private val dayOffsets = listOf(-2L, -1L, 0L, 2L, 1L)

private fun relativeDayOffsets(line: String): List<Long> =
    relativeDay.findAll(Normalizer.normalize(line, Normalizer.Form.NFC).lowercase()).mapNotNull { match ->
        dayOffsets.getOrNull(match.groupValues.drop(1).indexOfFirst { it.isNotEmpty() })
    }.toList()
private val halfHour = Regex("""\b(?:half(?:[ -]an?)?|a half)[ -]hour\b""", RegexOption.IGNORE_CASE)
private val oneHour = Regex("""\b(?:a|one)[ -]hour\b""", RegexOption.IGNORE_CASE)
private val quarterHour = Regex("""\b(?:a[ -])?quarter(?:[ -]of)?(?:[ -]an?)?[ -]hour\b""", RegexOption.IGNORE_CASE)
private val numberedBreak = Regex("""\b(\d+(?:\.\d+)?)[ -]*(minutes?|mins?|hours?|hrs?)\b""", RegexOption.IGNORE_CASE)
private val shortMinutes = Regex("""\b(\d+(?:\.\d+)?)m\b""", RegexOption.IGNORE_CASE)

// A quote may say a time or a break in words ("eight in the morning", "quarter to five", "forty five minute lunch").
// The checks below read a copy of the quote with the words written as digits; nothing else changes.
private val ones = listOf("one", "two", "three", "four", "five", "six", "seven", "eight", "nine")
private val teens = listOf("ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen")
private val tens = listOf("twenty", "thirty", "forty", "fifty")
private val tensWord = Regex("""\b(twenty|thirty|forty|fifty)(?:[ -](one|two|three|four|five|six|seven|eight|nine))?\b""")
private val smallWord = Regex("""\b(one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen)\b""")
private val pastTo = Regex("""\b(?:a )?(quarter|half) (past|to) (\d{1,2})\b""")
private val hourMinute = Regex("""(?<![\d:])(\d{1,2}) (?:(?:oh|o) (\d)|([1-5]\d))(?![\d:])""")
private val oClock = Regex("""\b(\d{1,2}) ?o['’]? ?clock\b""")
private val dayHalf = Regex("""\bin the (morning|afternoon|evening)\b""")

private fun spokenNumbers(text: String): String {
    val joined = tensWord.replace(text.lowercase()) { hit ->
        ((tens.indexOf(hit.groupValues[1]) + 2) * 10 + ones.indexOf(hit.groupValues[2]) + 1).toString()
    }
    return smallWord.replace(joined) { hit ->
        val word = hit.value
        (if (word in ones) ones.indexOf(word) + 1 else teens.indexOf(word) + 10).toString()
    }
}

private fun spokenTimes(quote: String): String {
    var text = spokenNumbers(quote).replace("noon", "12:00 pm").replace("midday", "12:00 pm").replace("midnight", "12:00 am")
    text = pastTo.replace(text) { hit ->
        val (part, way, hourText) = hit.destructured
        val hour = hourText.toInt()
        when {
            hour !in 1..12 -> hit.value
            way == "past" -> "$hour:${if (part == "half") "30" else "15"}"
            part == "quarter" -> "${if (hour == 1) 12 else hour - 1}:45"
            else -> hit.value
        }
    }
    text = oClock.replace(text) { it.groupValues[1] }
    text = hourMinute.replace(text) { hit ->
        val (hour, single, double) = hit.destructured
        "$hour:${if (single.isNotEmpty()) "0$single" else double}"
    }
    return dayHalf.replace(text) { if (it.groupValues[1] == "morning") "am" else "pm" }
}

private fun timeAppears(quote: String, time: String): Boolean {
    if (!clockTime.matches(time)) return false
    val hour = time.take(2).toInt()
    val minute = time.takeLast(2).toInt()
    return writtenTime.findAll(spokenTimes(quote)).any { hit ->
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

private fun breakAppears(quote: String, minutes: Int, hasBreakQuote: Boolean): Boolean = when {
    halfHour.containsMatchIn(quote) -> minutes == 30
    oneHour.containsMatchIn(quote) -> minutes == 60
    quarterHour.containsMatchIn(quote) -> minutes == 15
    else -> numberedBreak.findAll(spokenNumbers(quote)).any {
        val (value, unit) = it.destructured
        value.toDouble() * (if (unit.startsWith("h", true)) 60 else 1) == minutes.toDouble()
    } || (hasBreakQuote && shortMinutes.findAll(quote).any { it.groupValues[1].toDouble() == minutes.toDouble() })
}

fun shiftFromTimes(date: String, start: String, end: String, pause: Int, zone: String): JsonObject? {
    if (calendarDay(date) == null) return null
    val first = localStamp(date, start, zone) ?: return null
    val last = localStamp(if (end <= start) addDays(date, 1) else date, end, zone) ?: return null
    return buildJsonObject { put("date", date); put("start", first); put("end", last); put("unpaid_break_min", pause) }
        .takeIf { shiftMinutes(it) != null }
}

fun checkShiftLine(line: String, answer: JsonObject, today: String, zone: String, deviceAnswer: Boolean = false): List<JsonObject>? {
    val items = answer["shifts"] as? JsonArray ?: return null
    val offsets = if (deviceAnswer) relativeDayOffsets(line) else emptyList()
    val checkedTimes = mutableListOf<Pair<Long, Long>>()
    var previousEnd = 0
    // The line's own date wins over what the model calls it: it answered "today" for a line that names November 2.
    val written = lineDates(line, today)
    val only = written.singleOrNull()?.singleOrNull()
    fun dated(ref: String): String? {
        if (only != null) return only
        val named = resolveDayRef(ref, today)
        // Two dates, or a number date that reads two ways: kept only when the model names one of them.
        if (written.isNotEmpty()) return named?.takeIf { date -> written.any { date in it } }
        return named?.takeIf { ref.equals("today", true) || line.contains(ref, true) }
    }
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
        val next = items.getOrNull(index + 1) as? JsonObject
        val nextQuote = next?.shape("quotes")?.word("start").orEmpty()
        val nextStart = if (next == null) line.length
            else timeQuoteEnd(line, nextQuote, next.word("start").orEmpty(), endQuoteEnd) - nextQuote.length
        val breakRegionEnd = maxOf(endQuoteEnd, nextStart)
        val writtenBreak = readWrittenBreak(line.substring(previousEnd, breakRegionEnd))
        previousEnd = breakRegionEnd
        if (writtenBreak == null && pause > 0) {
            val breakQuote = quotes.word("break_min")
            val evidence = breakQuote ?: line
            if (!line.contains(evidence) || !breakAppears(evidence, pause, breakQuote != null)) return null
        }
        val date = dated(ref) ?: return null
        // Relative words can veto a proposal. They never supply its date.
        if (offsets.isNotEmpty()) {
            val current = calendarDay(today)?.toEpochDay() ?: return null
            val proposed = calendarDay(date)?.toEpochDay() ?: return null
            if (!offsets.all { it == proposed - current }) return null
        }
        val shift = shiftFromTimes(date, start, end, writtenBreak ?: pause, zone) ?: return null
        if ((shiftMinutes(shift) ?: 0) !in 1..(16 * 60)) return null
        if (deviceAnswer) {
            val begin = epochMinute(shift.word("start")) ?: return null
            val finish = epochMinute(shift.word("end")) ?: return null
            if (checkedTimes.any { (otherBegin, otherFinish) -> begin < otherFinish && otherBegin < finish }) return null
            checkedTimes.add(begin to finish)
        }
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
