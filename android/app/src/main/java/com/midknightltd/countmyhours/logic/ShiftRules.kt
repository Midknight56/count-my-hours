package com.midknightltd.countmyhours.logic

import java.util.Locale
import kotlinx.serialization.json.JsonObject

private val ruleDays = weekdays.map { it.lowercase(Locale.ROOT) }
private val weekdayAtStart = Regex("^(" + ruleDays.joinToString("|") + """)\b[\s,:]*""")
private const val RULE_TIME = """\d{1,2}(?::[0-5]\d)?(?:\s*[ap]m)?"""
private val timeRange = Regex("""\b($RULE_TIME)(?:\s+(?:to|till|until)\s+|(?<=\d)\s*-\s*(?=\d))($RULE_TIME)(?![\w:])""")
private val clockParts = Regex("""(\d{1,2})(?::(\d\d))?(?:\s*([ap])m)?""")
private const val DURATION = """\d+(?:\.\d+)?[ -]*(?:minutes?|mins?|m|hours?|hrs?)|half(?:[ -]an?)?[ -]hour|(?:an?|one)[ -]hour"""
private const val MARKER = """unpaid(?:\s+(?:lunch|break))?|lunch|break"""
private const val BEFORE_MARKER = """\s+(?:for\s+)?"""
private const val AFTER_MARKER = """(?:\s*:\s*|\s+(?:of\s+)?)"""
private val breakClause = Regex(
    """\b(?:a\s+)?(?:no\s+(?:unpaid\s+)?(?:lunch|break)""" +
        """|(?:$DURATION)${BEFORE_MARKER}paid\s+(?:lunch|break)""" +
        """|paid\s+(?:lunch|break)(?:$AFTER_MARKER(?:$DURATION))?""" +
        """|($DURATION)$BEFORE_MARKER(?:$MARKER)|(?:$MARKER)$AFTER_MARKER($DURATION))\b""",
)
private val durationNumber = Regex("""^\d+(?:\.\d+)?""")
private val hoursUnit = Regex("""^[ -]*h""")
private val workPrefix = Regex("""^(?:(?:i\s+)?worked|clocked)\b\s*""")
private val fromSuffix = Regex("""\bfrom\s*$""")
private val prefixPunctuation = Regex("""[\s,:]+$""")
private val breakJoiner = Regex("""\b(?:with|and)(?:\s+a)?\s*$""")
private val suffixPunctuation = Regex("""^[\s,:]+|[\s,:.]+$""")
private val lineEnd = Regex("""[\s.]*""")

private fun breakMinutes(hit: MatchResult): Int? {
    val amount = hit.groups[1]?.value ?: hit.groups[2]?.value ?: return 0
    if (amount.startsWith("half")) return 30
    val number = durationNumber.find(amount)?.value ?: return 60
    val minutes = number.toDouble() * if (hoursUnit.containsMatchIn(amount.drop(number.length))) 60 else 1
    return minutes.toInt().takeIf { it.toDouble() == minutes }
}

internal fun readWrittenBreak(line: String): Int? =
    breakClause.findAll(line.lowercase(Locale.ROOT)).singleOrNull()?.let(::breakMinutes)

private data class RuleClock(val hour: Int, val minutes: Int, val explicit: Boolean)

private fun clock(text: String): RuleClock? {
    val (hourText, minuteText, half) = clockParts.matchEntire(text)!!.destructured
    val hour = hourText.toInt()
    if (if (half.isNotEmpty()) hour !in 1..12 else hour > 23) return null
    val clockHour = when (half) {
        "a" -> hour % 12
        "p" -> hour % 12 + 12
        else -> hour
    }
    return RuleClock(hour, clockHour * 60 + (minuteText.toIntOrNull() ?: 0),
        half.isNotEmpty() || hour == 0 || hour > 12 || hourText.startsWith('0'))
}

private fun clockText(minutes: Int): String =
    "%02d:%02d".format(Locale.ROOT, minutes / 60, minutes % 60)

private fun ruleDay(text: String, today: String): String? {
    if (text.isEmpty()) return today
    val named = weekdayAtStart.find(text)
    val rest = if (named == null) text else text.drop(named.value.length)
    if (rest.isEmpty()) return resolveDayRef(named!!.groupValues[1], today)
    val date = if (rest == "today" || rest == "yesterday") resolveDayRef(rest, today) else writtenDate(rest, today.take(4))
    return date?.takeIf { named == null || ruleDays[weekday(it)] == named.groupValues[1] }
}

/** Read a single shift with enough detail to fill the pickers. */
fun readShiftByRules(line: String, today: String, zone: String): List<JsonObject>? {
    if (calendarDay(today) == null) return null
    val text = line.trim().lowercase(Locale.ROOT)
    for (hit in timeRange.findAll(text)) {
        val (from, to) = hit.destructured
        val before = text.substring(0, hit.range.first)
        val after = text.substring(hit.range.last + 1)
        val prefix = before.trim().replace(workPrefix, "").replace(fromSuffix, "").replace(prefixPunctuation, "")
        val breaks = breakClause.findAll(after).toList()
        if (breaks.size > 1) continue
        val written = breaks.firstOrNull()
        val suffix = (written?.let { after.substring(0, it.range.first) } ?: after)
            .replace(breakJoiner, "").replace(suffixPunctuation, "")
        if (written != null && !lineEnd.matches(after.substring(written.range.last + 1))) continue
        if (prefix.isNotEmpty() && suffix.isNotEmpty()) continue
        val date = ruleDay(prefix.ifEmpty { suffix }, today) ?: continue
        val pause = if (written == null) 0 else breakMinutes(written) ?: continue
        val start = clock(from) ?: continue
        val end = clock(to) ?: continue

        var finish = end.minutes
        val afternoon = finish + 720
        if (!end.explicit && finish < start.minutes && start.hour <= 12 && end.hour <= 11 && afternoon > start.minutes) {
            finish = afternoon
        }
        if (finish == start.minutes || (finish < start.minutes && !end.explicit)) continue
        val shift = shiftFromTimes(date, clockText(start.minutes), clockText(finish), pause, zone) ?: continue
        val minutes = shiftMinutes(shift) ?: continue
        if (minutes > 0 && minutes + pause <= 960) return listOf(shift)
    }
    return null
}
